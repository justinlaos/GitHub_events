module Ingestion
  class RunHistoryCleanup
    def initialize(retention_count: ENV.fetch("INGESTION_RUN_RETENTION_COUNT", 500).to_i, logger: Rails.logger)
      @retention_count = retention_count
      @logger = logger
    end

    def call(source:)
      return if retention_count <= 0

      stale_ids = IngestionRun.where(source: source).recent_first.offset(retention_count).pluck(:id)
      return if stale_ids.empty?

      IngestionRun.where(id: stale_ids).find_each(&:destroy!)
      logger.info("[ingest] pruned_runs source=#{source} count=#{stale_ids.size} retention=#{retention_count}")
    end

    private

    attr_reader :retention_count, :logger
  end
end
