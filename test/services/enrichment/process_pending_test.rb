require "test_helper"

module Enrichment
  class ProcessPendingTest < ActiveSupport::TestCase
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

    test "processes pending enrichments from the backlog" do
      push_event = ::PushEvent.create!(
        github_event_id: "backlog-1",
        event_type: "PushEvent",
        actor_identifier: 7,
        actor_api_url: "fixture://actors/octocat",
        repository_identifier: 42,
        repository_name: "octo/example",
        repository_api_url: "fixture://repos/octo/example",
        push_identifier: 9001,
        actor_login: "octocat",
        push_ref: "refs/heads/main",
        head_sha: "abcdef1234567890",
        before_sha: "1234567890abcdef",
        commit_count: 1,
        event_created_at: Time.zone.parse("2026-03-18T17:00:00Z"),
        enrichment_status: "pending",
        payload: {
          "actor" => { "id" => 7, "url" => "fixture://actors/octocat" },
          "repo" => { "name" => "octo/example", "url" => "fixture://repos/octo/example" },
          "payload" => {
            "repository_id" => 42,
            "push_id" => 9001,
            "ref" => "refs/heads/main",
            "head" => "abcdef1234567890",
            "before" => "1234567890abcdef",
            "commits" => [{ "message" => "Backlog commit" }]
          }
        }
      )

      resource_client = FakeResourceClient.new(resource_payloads)
      stats = Enrichment::ProcessPending.call(resource_client: resource_client)

      assert_equal 1, stats[:processed]
      assert_equal "completed", push_event.reload.enrichment_status
      assert_equal "octocat", push_event.github_actor.login
      assert_equal "octo/example", push_event.github_repository.full_name
      assert_equal 1, resource_client.fetch_counts["fixture://actors/octocat"]
      assert_equal 1, resource_client.fetch_counts["fixture://repos/octo/example"]
    end

    private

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
  end
end
