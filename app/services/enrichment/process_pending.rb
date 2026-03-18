require "uri"

module Enrichment
  class ProcessPending
    def self.call(...)
      new(...).call
    end

    def initialize(limit: ENV.fetch("ENRICHMENT_FAN_OUT_LIMIT", 20).to_i, scope: ::PushEvent.pending_enrichment, resource_client: Github::ResourceClient.new, logger: Rails.logger)
      @budget = Enrichment::FanoutBudget.new(limit: limit)
      @scope = scope
      @resource_client = resource_client
      @logger = logger
    end

    def call
      stats = { processed: 0, deferred: 0, failed: 0 }

      scope.find_each do |push_event|
        result = process(push_event)
        stats[result] += 1
      end

      logger.info(
        "[enrich] backlog_summary processed=#{stats[:processed]} deferred=#{stats[:deferred]} failed=#{stats[:failed]}"
      )
      stats
    end

    private

    attr_reader :budget, :scope, :resource_client, :logger

    def process(push_event)
      missing_urls = Enrichment::PushEvent.missing_resource_urls(
        push_event: push_event,
        event_payload: push_event.payload,
        resource_client: resource_client
      )

      unless budget.reserve(missing_urls)
        push_event.mark_enrichment_deferred!("fan-out limit reached while processing enrichment backlog")
        logger.warn(
          "[enrich] deferred event_id=#{push_event.github_event_id} reason=fanout_limit remaining=#{budget.remaining}"
        )
        return :deferred
      end

      Enrichment::PushEvent.call(
        push_event: push_event,
        event_payload: push_event.payload,
        resource_client: resource_client
      )
      logger.info("[enrich] processed event_id=#{push_event.github_event_id}")
      :processed
    rescue Github::RateLimitedError, Github::TransientError => error
      push_event.mark_enrichment_deferred!("#{error.class}: #{error.message}")
      logger.warn(
        "[enrich] deferred event_id=#{push_event.github_event_id} error=#{error.class} message=#{error.message}"
      )
      :deferred
    rescue Github::ResourceClient::Error, Errno::ENOENT, ActiveRecord::RecordInvalid, URI::InvalidURIError => error
      push_event.mark_enrichment_failed!("#{error.class}: #{error.message}")
      logger.error(
        "[enrich] failed event_id=#{push_event.github_event_id} error=#{error.class} message=#{error.message}"
      )
      :failed
    end
  end
end
