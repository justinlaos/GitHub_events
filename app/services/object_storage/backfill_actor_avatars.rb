module ObjectStorage
  class BackfillActorAvatars
    def self.call(...)
      new(...).call
    end

    def initialize(scope: GithubActor.where.not(avatar_url: [nil, ""]), binary_resource_client: Github::BinaryResourceClient.new, storage_client: ObjectStorage::Client.new, logger: Rails.logger)
      @scope = scope
      @binary_resource_client = binary_resource_client
      @storage_client = storage_client
      @logger = logger
    end

    def call
      stats = { processed: 0, skipped: 0, failed: 0 }

      scope.reorder(nil).find_each do |actor|
        if actor.avatar_stored? && actor.avatar_source_url == actor.avatar_url
          stats[:skipped] += 1
          next
        end

        ObjectStorage::AvatarSync.call(
          actor: actor,
          binary_resource_client: binary_resource_client,
          storage_client: storage_client
        )
        stats[:processed] += 1
      rescue StandardError => error
        stats[:failed] += 1
        logger.error("[object_storage] avatar_backfill_failed actor_id=#{actor.id} error=#{error.class} message=#{error.message}")
      end

      logger.info(
        "[object_storage] avatar_backfill_summary processed=#{stats[:processed]} skipped=#{stats[:skipped]} failed=#{stats[:failed]}"
      )
      stats
    end

    private

    attr_reader :scope, :binary_resource_client, :storage_client, :logger
  end
end
