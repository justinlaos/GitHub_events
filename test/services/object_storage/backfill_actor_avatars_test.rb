require "test_helper"

module ObjectStorage
  class BackfillActorAvatarsTest < ActiveSupport::TestCase
    class FakeBinaryClient
      def initialize(response)
        @response = response
      end

      def fetch(_url)
        @response
      end
    end

    class FakeStorageClient
      attr_reader :uploads

      def initialize
        @uploads = {}
      end

      def upload(key:, body:, content_type:)
        uploads[key] = { body: body, content_type: content_type }
      end

      def delete(_key); end
    end

    test "backfills avatars only for actors missing stored objects" do
      stored_actor = GithubActor.create!(
        github_actor_id: 7,
        login: "stored",
        api_url: "fixture://actors/stored",
        html_url: "https://github.com/stored",
        avatar_url: "fixture://avatars/octocat.svg",
        avatar_source_url: "fixture://avatars/octocat.svg",
        avatar_storage_key: "avatars/github_actor/7/already.svg",
        avatar_content_type: "image/svg+xml",
        avatar_byte_size: 12,
        avatar_stored_at: Time.current,
        profile_type: "User",
        payload: { "id" => 7, "login" => "stored" },
        enriched_at: Time.current
      )
      missing_actor = GithubActor.create!(
        github_actor_id: 8,
        login: "missing",
        api_url: "fixture://actors/missing",
        html_url: "https://github.com/missing",
        avatar_url: "fixture://avatars/octocat.svg",
        profile_type: "User",
        payload: { "id" => 8, "login" => "missing" },
        enriched_at: Time.current
      )

      stats = ObjectStorage::BackfillActorAvatars.call(
        scope: GithubActor.order(:id),
        binary_resource_client: FakeBinaryClient.new(
          Github::BinaryResourceClient::Response.new(
            body: "<svg>avatar</svg>",
            content_type: "image/svg+xml",
            source_url: "fixture://avatars/octocat.svg"
          )
        ),
        storage_client: FakeStorageClient.new
      )

      assert_equal 1, stats[:processed]
      assert_equal 1, stats[:skipped]
      assert stored_actor.reload.avatar_stored?
      assert missing_actor.reload.avatar_stored?
    end
  end
end
