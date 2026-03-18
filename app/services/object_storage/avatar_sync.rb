require "digest"

module ObjectStorage
  class AvatarSync
    def self.call(...)
      new(...).call
    end

    def initialize(actor:, binary_resource_client:, storage_client:, logger: Rails.logger)
      @actor = actor
      @binary_resource_client = binary_resource_client
      @storage_client = storage_client
      @logger = logger
    end

    def call
      avatar_url = actor.avatar_url
      return if avatar_url.blank?
      return if actor.avatar_stored? && actor.avatar_source_url == avatar_url

      previous_key = actor.avatar_storage_key
      response = binary_resource_client.fetch(avatar_url)
      key = build_key(actor, response.content_type)

      storage_client.upload(key: key, body: response.body, content_type: response.content_type)

      actor.update!(
        avatar_source_url: response.source_url,
        avatar_storage_key: key,
        avatar_content_type: response.content_type,
        avatar_byte_size: response.body.bytesize,
        avatar_stored_at: Time.current
      )

      if previous_key.present? && previous_key != key
        storage_client.delete(previous_key)
        logger.info("[object_storage] deleted stale_avatar actor_id=#{actor.id} key=#{previous_key}")
      end
    end

    private

    attr_reader :actor, :binary_resource_client, :storage_client, :logger

    def build_key(actor, content_type)
      extension = Rack::Mime::MIME_TYPES.invert[content_type] || File.extname(URI.parse(actor.avatar_url).path)
      "avatars/github_actor/#{actor.github_actor_id || actor.id}/#{Digest::SHA256.hexdigest(actor.avatar_url)}#{extension}"
    end
  end
end
