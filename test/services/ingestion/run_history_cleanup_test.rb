require "test_helper"

module Ingestion
  class RunHistoryCleanupTest < ActiveSupport::TestCase
    test "retains only the configured number of recent runs and nullifies event references" do
      old_run = IngestionRun.create!(
        source: "github_events_feed",
        status: "completed",
        records_processed: 1,
        started_at: 3.minutes.ago,
        finished_at: 3.minutes.ago
      )
      middle_run = IngestionRun.create!(
        source: "github_events_feed",
        status: "completed",
        records_processed: 1,
        started_at: 2.minutes.ago,
        finished_at: 2.minutes.ago
      )
      recent_run = IngestionRun.create!(
        source: "github_events_feed",
        status: "completed",
        records_processed: 1,
        started_at: 1.minute.ago,
        finished_at: 1.minute.ago
      )

      push_event = PushEvent.create!(
        ingestion_run: old_run,
        github_event_id: "cleanup-1",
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
            "commits" => [{ "message" => "Cleanup commit" }]
          }
        }
      )

      Ingestion::RunHistoryCleanup.new(retention_count: 2).call(source: "github_events_feed")

      assert_nil push_event.reload.ingestion_run_id
      assert_nil IngestionRun.find_by(id: old_run.id)
      assert IngestionRun.find_by(id: middle_run.id)
      assert IngestionRun.find_by(id: recent_run.id)
    end
  end
end
