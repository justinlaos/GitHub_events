require "test_helper"

class PushEventFlowTest < ActionDispatch::IntegrationTest
  test "ingests deterministic fixture data and exposes it through the UI" do
    run = Ingestion::Run.call(
      events_client: Github::FileEventsClient.new(path: Rails.root.join("test/fixtures/files/github_events.json")),
      resource_client: Github::ResourceClient.new
    )

    assert_equal "completed", run.status
    assert_equal 1, run.records_processed

    push_event = PushEvent.find_by!(github_event_id: "3001")

    get push_events_url

    assert_response :success
    assert_includes response.body, push_event.github_event_id
    assert_includes response.body, push_event.repository_name
    assert_includes response.body, push_event.push_identifier.to_s

    get push_event_url(push_event.github_event_id)

    assert_response :success
    assert_includes response.body, "Push event"
    assert_includes response.body, "Raw payload"
    assert_includes response.body, push_event.head_sha
    assert_includes response.body, push_event.before_sha
    assert_includes response.body, "Fixture commit"
    assert_includes response.body, "octo/example"
    assert_includes response.body, avatar_github_actor_path(push_event.github_actor)
  end
end
