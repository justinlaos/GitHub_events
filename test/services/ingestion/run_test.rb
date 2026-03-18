require "test_helper"
require "stringio"

module Ingestion
  class RunTest < ActiveSupport::TestCase
    FakeClient = Struct.new(:events) do
      def fetch_events
        events
      end
    end

    class FakeLease
      attr_reader :released_sources

      def initialize(acquired:)
        @acquired = acquired
        @released_sources = []
      end

      def acquire(source:)
        @source = source
        @acquired
      end

      def release(source:)
        @released_sources << source
      end
    end

    class FakeCleanup
      attr_reader :sources

      def initialize
        @sources = []
      end

      def call(source:)
        @sources << source
      end
    end

    class FakeResourceClient
      attr_reader :fetch_counts

      def initialize(resources)
        @resources = resources
        @fetch_counts = Hash.new(0)
      end

      def fetch_resource(url)
        @fetch_counts[url] += 1
        @resources.fetch(url)
      end
    end

    test "ingests only push events and enriches them durably" do
      resource_client = FakeResourceClient.new(resource_payloads)
      client = FakeClient.new([
        github_event("1001", type: "PushEvent"),
        github_event("1002", type: "WatchEvent"),
        github_event("1003", type: "PushEvent", repo_name: "acme/rocket", commits: ["Ship it"])
      ])

      assert_difference({"IngestionRun.count" => 1, "PushEvent.count" => 2, "GithubActor.count" => 1, "GithubRepository.count" => 1}) do
        run = Ingestion::Run.call(events_client: client, resource_client: resource_client)

        assert_equal "completed", run.status
        assert_equal 2, run.records_processed
        assert_equal "github_events_feed", run.source
        assert_not_nil run.started_at
        assert_not_nil run.finished_at
        assert_nil run.error_message
      end

      event = PushEvent.find_by!(github_event_id: "1003")
      assert_equal 7, event.actor_identifier
      assert_equal "fixture://actors/octocat", event.actor_api_url
      assert_equal 42, event.repository_identifier
      assert_equal "acme/rocket", event.repository_name
      assert_equal "fixture://repos/octo/example", event.repository_api_url
      assert_equal 9001, event.push_identifier
      assert_equal "octocat", event.actor_login
      assert_equal "refs/heads/main", event.push_ref
      assert_equal "abcdef1234567890", event.head_sha
      assert_equal "1234567890abcdef", event.before_sha
      assert_equal 1, event.commit_count
      assert_equal "Ship it", event.commit_messages.first
      assert_equal "User", event.github_actor.profile_type
      assert_equal "Ruby", event.github_repository.language
      assert_equal "completed", event.enrichment_status
      assert event.github_actor.avatar_stored?
      assert_equal "fixture://avatars/octocat.svg", event.github_actor.avatar_source_url
      assert_equal 1, resource_client.fetch_counts["fixture://actors/octocat"]
      assert_equal 1, resource_client.fetch_counts["fixture://repos/octo/example"]
    end

    test "skips ingestion when another run already holds the lease" do
      cleanup = FakeCleanup.new
      lease = FakeLease.new(acquired: false)

      run = Ingestion::Run.call(
        events_client: FakeClient.new([github_event("lease-1", type: "PushEvent")]),
        resource_client: FakeResourceClient.new(resource_payloads),
        lease: lease,
        history_cleanup: cleanup
      )

      assert_equal "skipped", run.status
      assert_equal 0, run.records_processed
      assert_match(/already active/, run.message)
      assert_equal 0, IngestionRun.count
      assert_empty cleanup.sources
      assert_empty lease.released_sources
    end

    test "is repeatable and avoids repeated enrichment fetches" do
      resource_client = FakeResourceClient.new(resource_payloads)
      client = FakeClient.new([github_event("2001", type: "PushEvent")])

      first_run = Ingestion::Run.call(events_client: client, resource_client: resource_client)
      second_run = Ingestion::Run.call(events_client: client, resource_client: resource_client)

      assert_equal 1, first_run.records_processed
      assert_equal 0, second_run.records_processed
      assert_equal 1, PushEvent.where(github_event_id: "2001").count
      assert_equal 1, GithubActor.count
      assert_equal 1, GithubRepository.count
      assert_equal "completed", PushEvent.find_by!(github_event_id: "2001").enrichment_status
      assert_equal 1, resource_client.fetch_counts["fixture://actors/octocat"]
      assert_equal 1, resource_client.fetch_counts["fixture://repos/octo/example"]
    end

    test "can ingest from deterministic event and resource fixtures" do
      client = Github::FileEventsClient.new(path: Rails.root.join("test/fixtures/files/github_events.json"))
      resource_client = Github::ResourceClient.new

      assert_difference("PushEvent.count", 1) do
        run = Ingestion::Run.call(events_client: client, resource_client: resource_client)
        assert_equal 1, run.records_processed
      end

      event = PushEvent.find_by!(github_event_id: "3001")
      assert_equal "octocat", event.github_actor.login
      assert_equal "octo/example", event.github_repository.full_name
      assert_equal "completed", event.enrichment_status
      assert event.github_actor.avatar_stored?
    end

    test "can persist events without inline enrichment in non-blocking mode" do
      resource_client = FakeResourceClient.new(resource_payloads)
      client = FakeClient.new([github_event("5001", type: "PushEvent")])

      run = Ingestion::Run.call(events_client: client, resource_client: resource_client, enrich_inline: false)

      assert_equal 1, run.records_processed
      event = PushEvent.find_by!(github_event_id: "5001")
      assert_equal "pending", event.enrichment_status
      assert_nil event.github_actor
      assert_nil event.github_repository
      assert_equal 0, resource_client.fetch_counts["fixture://actors/octocat"]
      assert_equal 0, resource_client.fetch_counts["fixture://repos/octo/example"]
    end

    test "defers enrichment when the fan-out limit is exhausted" do
      resource_client = FakeResourceClient.new(resource_payloads)
      client = FakeClient.new([github_event("6001", type: "PushEvent")])

      run = Ingestion::Run.call(
        events_client: client,
        resource_client: resource_client,
        enrichment_fan_out_limit: 0
      )

      assert_equal 1, run.records_processed
      event = PushEvent.find_by!(github_event_id: "6001")
      assert_equal "deferred", event.enrichment_status
      assert_match(/fan-out limit reached/, event.enrichment_error_message)
      assert_equal 0, resource_client.fetch_counts["fixture://actors/octocat"]
      assert_equal 0, resource_client.fetch_counts["fixture://repos/octo/example"]
    end

    test "does not overwrite an existing event when a duplicate id arrives with conflicting payload" do
      resource_client = FakeResourceClient.new(resource_payloads)
      initial_run = Ingestion::Run.call(
        events_client: FakeClient.new([github_event("7001", type: "PushEvent")]),
        resource_client: resource_client
      )
      assert_equal 1, initial_run.records_processed

      conflicting_event = github_event("7001", type: "PushEvent", repo_name: "evil/rewrite")
      logs = capture_logs do
        run = Ingestion::Run.call(
          events_client: FakeClient.new([conflicting_event]),
          resource_client: resource_client
        )

        assert_equal "completed", run.status
        assert_equal 0, run.records_processed
      end

      event = PushEvent.find_by!(github_event_id: "7001")
      assert_equal "octo/example", event.repository_name
      assert_includes logs, "conflicted event_id=7001"
    end

    test "skips malformed push events and continues processing valid ones" do
      resource_client = FakeResourceClient.new(resource_payloads)
      client = FakeClient.new([
        github_event("broken", type: "PushEvent").tap { |event| event.delete("created_at") },
        github_event("4001", type: "PushEvent")
      ])

      logs = capture_logs do
        run = Ingestion::Run.call(events_client: client, resource_client: resource_client)
        assert_equal "completed", run.status
        assert_equal 1, run.records_processed
      end

      assert_equal 1, PushEvent.count
      assert_includes logs, "skipped malformed_push_event"
      assert_includes logs, "summary processed=1"
    end

    test "marks the ingestion run as failed when the source errors" do
      error = assert_raises(RuntimeError) do
        Ingestion::Run.call(events_client: Class.new do
          def fetch_events
            raise "boom"
          end
        end.new)
      end

      assert_equal "boom", error.message

      run = IngestionRun.last
      assert_equal "failed", run.status
      assert_equal "RuntimeError: boom", run.error_message
      assert_not_nil run.finished_at
    end

    private

    def github_event(id, type:, repo_name: "octo/example", commits: ["Commit message"])
      {
        "id" => id,
        "type" => type,
        "created_at" => "2026-03-18T17:00:00Z",
        "repo" => {
          "name" => repo_name,
          "url" => "fixture://repos/octo/example"
        },
        "actor" => {
          "id" => 7,
          "login" => "octocat",
          "url" => "fixture://actors/octocat"
        },
        "payload" => {
          "repository_id" => 42,
          "push_id" => 9001,
          "ref" => "refs/heads/main",
          "head" => "abcdef1234567890",
          "before" => "1234567890abcdef",
          "size" => commits.size,
          "commits" => commits.map { |message| { "message" => message } }
        }
      }
    end

    def resource_payloads
      {
        "fixture://actors/octocat" => {
          "id" => 7,
          "login" => "octocat",
          "html_url" => "https://github.com/octocat",
          "avatar_url" => "fixture://avatars/octocat.svg",
          "type" => "User"
        },
        "fixture://repos/octo/example" => {
          "id" => 42,
          "full_name" => "octo/example",
          "html_url" => "https://github.com/octo/example",
          "description" => "Example repository",
          "private" => false,
          "fork" => false,
          "language" => "Ruby",
          "stargazers_count" => 12,
          "forks_count" => 3,
          "watchers_count" => 12,
          "open_issues_count" => 1,
          "default_branch" => "main"
        }
      }
    end

    def capture_logs
      original_logger = Rails.logger
      io = StringIO.new
      Rails.logger = ActiveSupport::Logger.new(io)
      yield
      io.string
    ensure
      Rails.logger = original_logger
    end
  end
end
