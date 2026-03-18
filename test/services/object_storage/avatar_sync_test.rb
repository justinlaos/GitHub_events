require "test_helper"

module ObjectStorage
  class AvatarSyncTest < ActiveSupport::TestCase
    class FakeBinaryClient
      attr_reader :fetch_count

      def initialize(responses)
        @responses = responses
        @fetch_count = Hash.new(0)
      end

      def fetch(url)
        @fetch_count[url] += 1
        @responses.fetch(url)
      end
    end

    class FakeStorageClient
      attr_reader :uploads, :deleted_keys

      def initialize
        @uploads = {}
        @deleted_keys = []
      end

      def upload(key:, body:, content_type:)
        uploads[key] = { body: body, content_type: content_type }
      end

      def delete(key)
        deleted_keys << key
        uploads.delete(key)
      end
    end

    test "stores an avatar once and skips unnecessary re-downloads" do
      actor = github_actor(avatar_url: "fixture://avatars/octocat.svg")
      binary_client = FakeBinaryClient.new(
        "fixture://avatars/octocat.svg" => Github::BinaryResourceClient::Response.new(
          body: "<svg>one</svg>",
          content_type: "image/svg+xml",
          source_url: "fixture://avatars/octocat.svg"
        )
      )
      storage_client = FakeStorageClient.new

      ObjectStorage::AvatarSync.call(actor: actor, binary_resource_client: binary_client, storage_client: storage_client)
      actor.reload
      first_key = actor.avatar_storage_key

      ObjectStorage::AvatarSync.call(actor: actor, binary_resource_client: binary_client, storage_client: storage_client)

      assert actor.reload.avatar_stored?
      assert_equal 1, binary_client.fetch_count["fixture://avatars/octocat.svg"]
      assert_equal first_key, actor.avatar_storage_key
      assert_empty storage_client.deleted_keys
    end

    test "replaces and deletes the old avatar object when the source changes" do
      actor = github_actor(
        avatar_url: "fixture://avatars/octocat.svg",
        avatar_source_url: "fixture://avatars/old.svg",
        avatar_storage_key: "avatars/github_actor/7/old.svg",
        avatar_content_type: "image/svg+xml",
        avatar_byte_size: 10,
        avatar_stored_at: 1.hour.ago
      )
      binary_client = FakeBinaryClient.new(
        "fixture://avatars/octocat.svg" => Github::BinaryResourceClient::Response.new(
          body: "<svg>new</svg>",
          content_type: "image/svg+xml",
          source_url: "fixture://avatars/octocat.svg"
        )
      )
      storage_client = FakeStorageClient.new

      ObjectStorage::AvatarSync.call(actor: actor, binary_resource_client: binary_client, storage_client: storage_client)

      actor.reload
      assert_equal "fixture://avatars/octocat.svg", actor.avatar_source_url
      assert_includes storage_client.deleted_keys, "avatars/github_actor/7/old.svg"
      assert_equal 1, binary_client.fetch_count["fixture://avatars/octocat.svg"]
    end

    private

    def github_actor(**attributes)
      GithubActor.create!(
        {
          github_actor_id: 7,
          login: "octocat",
          api_url: "fixture://actors/octocat",
          html_url: "https://github.com/octocat",
          avatar_url: "fixture://avatars/octocat.svg",
          profile_type: "User",
          payload: { "id" => 7, "login" => "octocat", "avatar_url" => "fixture://avatars/octocat.svg" },
          enriched_at: Time.current
        }.merge(attributes)
      )
    end
  end
end
