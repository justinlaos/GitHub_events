require "test_helper"

class PushEventsControllerTest < ActionDispatch::IntegrationTest
  setup do
    actor = GithubActor.create!(
      github_actor_id: 7,
      login: "octocat",
      api_url: "fixture://actors/octocat",
      html_url: "https://github.com/octocat",
      avatar_url: "fixture://avatars/octocat.svg",
      avatar_source_url: "fixture://avatars/octocat.svg",
      avatar_storage_key: "avatars/github_actor/7/existing.svg",
      avatar_content_type: "image/svg+xml",
      avatar_byte_size: 128,
      avatar_stored_at: Time.current,
      profile_type: "User",
      payload: { "id" => 7, "login" => "octocat" },
      enriched_at: Time.current
    )

    repository = GithubRepository.create!(
      repository_identifier: 4242,
      full_name: "octo/example",
      api_url: "fixture://repos/octo/example",
      html_url: "https://github.com/octo/example",
      description: "Example repository",
      private: false,
      fork: false,
      language: "Ruby",
      stargazers_count: 12,
      forks_count: 3,
      watchers_count: 12,
      open_issues_count: 1,
      default_branch: "main",
      payload: { "id" => 4242, "full_name" => "octo/example" },
      enriched_at: Time.current
    )

    @push_event = PushEvent.create!(
      github_event_id: "12345",
      event_type: "PushEvent",
      github_actor: actor,
      github_repository: repository,
      actor_identifier: 7,
      actor_api_url: "fixture://actors/octocat",
      repository_identifier: 4242,
      repository_name: "octo/example",
      repository_api_url: "fixture://repos/octo/example",
      push_identifier: 9898,
      actor_login: "octocat",
      push_ref: "refs/heads/main",
      head_sha: "deadbeef1234",
      before_sha: "beadfeed4321",
      commit_count: 1,
      event_created_at: Time.zone.parse("2026-03-18T17:00:00Z"),
      enrichment_status: "completed",
      enrichment_attempted_at: Time.current,
      payload: {
        "actor" => {
          "id" => 7,
          "url" => "fixture://actors/octocat"
        },
        "repo" => {
          "url" => "fixture://repos/octo/example"
        },
        "payload" => {
          "repository_id" => 4242,
          "push_id" => 9898,
          "ref" => "refs/heads/main",
          "head" => "deadbeef1234",
          "before" => "beadfeed4321",
          "commits" => [
            { "message" => "Initial commit" }
          ]
        }
      }
    )
  end

  test "lists stored push events" do
    get push_events_url

    assert_response :success
    assert_includes response.body, @push_event.github_event_id
    assert_includes response.body, @push_event.repository_identifier.to_s
    assert_includes response.body, @push_event.push_identifier.to_s
    assert_includes response.body, @push_event.repository_name
  end

  test "shows a stored push event" do
    get push_event_url(@push_event.github_event_id)

    assert_response :success
    assert_includes response.body, @push_event.head_sha
    assert_includes response.body, @push_event.before_sha
    assert_includes response.body, "Contributor"
    assert_includes response.body, "Ruby"
    assert_includes response.body, avatar_github_actor_path(@push_event.github_actor)
    assert_includes response.body, "Initial commit"
    assert_includes response.body, "&quot;commits&quot;"
  end

  test "shows a live avatar fallback when object storage is missing" do
    @push_event.github_actor.update!(
      avatar_source_url: nil,
      avatar_storage_key: nil,
      avatar_content_type: nil,
      avatar_byte_size: nil,
      avatar_stored_at: nil
    )

    get push_event_url(@push_event.github_event_id)

    assert_response :success
    assert_includes response.body, "Live avatar preview"
    assert_includes response.body, @push_event.github_actor.avatar_url
  end
end
