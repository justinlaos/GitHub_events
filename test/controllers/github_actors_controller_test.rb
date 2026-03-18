require "test_helper"

class GithubActorsControllerTest < ActionDispatch::IntegrationTest
  test "streams a stored avatar from object storage" do
    actor = GithubActor.create!(
      github_actor_id: 7,
      login: "octocat",
      api_url: "fixture://actors/octocat",
      html_url: "https://github.com/octocat",
      avatar_url: "fixture://avatars/octocat.svg",
      avatar_source_url: "fixture://avatars/octocat.svg",
      avatar_storage_key: "avatars/test/octocat.svg",
      avatar_content_type: "image/svg+xml",
      avatar_byte_size: 16,
      avatar_stored_at: Time.current,
      profile_type: "User",
      payload: { "id" => 7, "login" => "octocat" },
      enriched_at: Time.current
    )

    ObjectStorage::Client.new.upload(
      key: actor.avatar_storage_key,
      body: "<svg xmlns=\"http://www.w3.org/2000/svg\"></svg>",
      content_type: actor.avatar_content_type
    )

    get avatar_github_actor_url(actor)

    assert_response :success
    assert_equal "image/svg+xml", response.media_type
    assert_includes response.body, "<svg"
  end
end
