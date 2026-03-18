require "uri"

module Ingestion
  class Run
    SOURCE = "github_events_feed".freeze
    SkippedRun = Struct.new(:id, :status, :records_processed, :message, keyword_init: true)
    MALFORMED_EVENT_ERRORS = [
      ActiveRecord::RecordInvalid,
      ArgumentError,
      KeyError,
      TypeError,
      URI::InvalidURIError
    ].freeze

    def self.call(...)
      new(...).call
    end

    def initialize(
      events_client: default_events_client,
      resource_client: default_resource_client,
      enrich_inline: ENV.fetch("ENRICH_INLINE", "1") != "0",
      enrichment_fan_out_limit: ENV.fetch("ENRICHMENT_FAN_OUT_LIMIT", 20).to_i,
      lease: Ingestion::Lease.new,
      history_cleanup: Ingestion::RunHistoryCleanup.new
    )
      @events_client = events_client
      @resource_client = resource_client
      @enrich_inline = enrich_inline
      @fanout_budget = Enrichment::FanoutBudget.new(limit: enrichment_fan_out_limit)
      @lease = lease
      @history_cleanup = history_cleanup
    end

    def call
      Rails.logger.info("[ingest] starting source=#{SOURCE}")
      lease_acquired = lease.acquire(source: SOURCE)

      unless lease_acquired
        Rails.logger.warn("[ingest] skipped source=#{SOURCE} reason=lock_unavailable")
        return SkippedRun.new(
          status: "skipped",
          records_processed: 0,
          message: "another ingestion run is already active"
        )
      end

      run = IngestionRun.create!(status: "running", started_at: Time.current, source: SOURCE)
      records_processed = persist_push_events(run)
      run.finish!(records_processed: records_processed)
      history_cleanup.call(source: SOURCE)

      Rails.logger.info("[ingest] completed run_id=#{run.id} records=#{records_processed}")
      run
    rescue StandardError => error
      run&.fail!(error)
      history_cleanup.call(source: SOURCE) if run
      Rails.logger.error("[ingest] failed error=#{error.class} message=#{error.message}")
      raise
    ensure
      lease.release(source: SOURCE) if lease_acquired
    end

    private

    attr_reader :events_client, :resource_client, :enrich_inline, :fanout_budget, :lease, :history_cleanup

    def persist_push_events(run)
      events = events_client.fetch_events
      raise MalformedPayloadError, "expected an array of events" unless events.is_a?(Array)

      Rails.logger.info("[ingest] fetched total_events=#{events.size}")

      stats = { processed: 0, skipped: 0, existing: 0, ignored: 0, deferred: 0, conflicted: 0 }

      events.each do |event|
        unless event.is_a?(Hash)
          stats[:skipped] += 1
          Rails.logger.warn("[ingest] skipped malformed event reason=non_hash_payload")
          next
        end

        unless event["type"] == "PushEvent"
          stats[:ignored] += 1
          next
        end

        result = process_push_event(run, event)
        result.each { |key, value| stats[key] += value }
      end

      Rails.logger.info(
        "[ingest] summary processed=#{stats[:processed]} existing=#{stats[:existing]} " \
        "skipped=#{stats[:skipped]} deferred=#{stats[:deferred]} conflicted=#{stats[:conflicted]} ignored=#{stats[:ignored]}"
      )

      stats[:processed]
    rescue MalformedPayloadError => error
      Rails.logger.error("[ingest] malformed_feed error=#{error.message}")
      raise
    end

    def process_push_event(run, event)
      created = false
      conflicted = nil
      push_event = nil
      enrichment_result = :processed

      ::PushEvent.transaction do
        push_event = PushEvent.find_or_initialize_by(github_event_id: event.fetch("id"))
        created = push_event.new_record?

        if created
          push_event.assign_attributes(normalized_attributes(event))
          push_event.ingestion_run ||= run
          push_event.save!
        else
          if payload_conflict?(push_event, event)
            conflicted = conflict_result(push_event, event)
          else
            backfill_existing_event!(push_event, event)
          end
        end

        enrichment_result = handle_enrichment(push_event, event) unless conflicted
      end

      return conflicted if conflicted

      if created
        Rails.logger.info("[ingest] processed event_id=#{push_event.github_event_id} repo=#{push_event.repository_name}")
        result = { processed: 1, existing: 0, skipped: 0, ignored: 0, deferred: 0 }
        result[:deferred] = 1 if enrichment_result == :deferred
        result
      else
        Rails.logger.info("[ingest] existing event_id=#{push_event.github_event_id} repo=#{push_event.repository_name}")
        result = { processed: 0, existing: 1, skipped: 0, ignored: 0, deferred: 0 }
        result[:deferred] = 1 if enrichment_result == :deferred
        result
      end
    rescue *MALFORMED_EVENT_ERRORS => error
      Rails.logger.warn(
        "[ingest] skipped malformed_push_event event_id=#{event['id'] || 'unknown'} " \
        "error=#{error.class} message=#{error.message}"
      )
      { processed: 0, existing: 0, skipped: 1, ignored: 0, deferred: 0 }
    rescue ActiveRecord::RecordNotUnique
      push_event = PushEvent.find_by!(github_event_id: event.fetch("id"))
      Rails.logger.info("[ingest] existing event_id=#{push_event.github_event_id} repo=#{push_event.repository_name} reason=concurrent_insert")
      { processed: 0, existing: 1, skipped: 0, ignored: 0, deferred: 0, conflicted: 0 }
    rescue Github::RateLimitedError, Github::TransientError => error
      push_event&.mark_enrichment_deferred!("#{error.class}: #{error.message}")
      Rails.logger.warn(
        "[ingest] deferred enrichment_failure event_id=#{event['id'] || 'unknown'} " \
        "error=#{error.class} message=#{error.message}"
      )
      { processed: created ? 1 : 0, existing: created ? 0 : 1, skipped: 0, ignored: 0, deferred: 1, conflicted: 0 }
    rescue Github::ResourceClient::Error, Errno::ENOENT => error
      push_event&.mark_enrichment_failed!("#{error.class}: #{error.message}")
      Rails.logger.error(
        "[ingest] failed enrichment_failure event_id=#{event['id'] || 'unknown'} " \
        "error=#{error.class} message=#{error.message}"
      )
      { processed: created ? 1 : 0, existing: created ? 0 : 1, skipped: 1, ignored: 0, deferred: 0, conflicted: 0 }
    end

    def normalized_attributes(event)
      event_created_at = Time.zone.parse(event.fetch("created_at"))
      raise ArgumentError, "created_at could not be parsed" unless event_created_at

      {
        event_type: event.fetch("type"),
        actor_identifier: event.dig("actor", "id"),
        actor_api_url: event.dig("actor", "url"),
        repository_identifier: event.dig("payload", "repository_id"),
        repository_name: event.dig("repo", "name"),
        repository_api_url: event.dig("repo", "url"),
        push_identifier: event.dig("payload", "push_id"),
        actor_login: event.dig("actor", "login"),
        push_ref: event.dig("payload", "ref"),
        head_sha: event.dig("payload", "head"),
        before_sha: event.dig("payload", "before"),
        commit_count: event.dig("payload", "size") || Array(event.dig("payload", "commits")).size,
        event_created_at: event_created_at,
        payload: event
      }
    end

    def default_events_client
      file_path = ENV["GITHUB_EVENTS_SOURCE_FILE"].presence
      return Github::FileEventsClient.new(path: file_path) if file_path

      Github::PublicEventsClient.new
    end

    def default_resource_client
      Github::ResourceClient.new
    end

    def handle_enrichment(push_event, event)
      return :processed unless push_event.needs_enrichment?

      if !enrich_inline
        push_event.mark_enrichment_pending!("deferred for separate enrichment processing")
        Rails.logger.info("[ingest] queued event_id=#{push_event.github_event_id} mode=non_blocking")
        return :deferred
      end

      missing_urls = Enrichment::PushEvent.missing_resource_urls(
        push_event: push_event,
        event_payload: event,
        resource_client: resource_client
      )

      unless fanout_budget.reserve(missing_urls)
        push_event.mark_enrichment_deferred!("fan-out limit reached during ingestion")
        Rails.logger.warn(
          "[ingest] deferred event_id=#{push_event.github_event_id} reason=fanout_limit remaining=#{fanout_budget.remaining}"
        )
        return :deferred
      end

      Enrichment::PushEvent.call(
        push_event: push_event,
        event_payload: event,
        resource_client: resource_client
      )
      :processed
    end

    def payload_conflict?(push_event, incoming_event)
      push_event.payload.present? && push_event.payload != incoming_event
    end

    def conflict_result(push_event, incoming_event)
      Rails.logger.error(
        "[ingest] conflicted event_id=#{push_event.github_event_id} repo=#{push_event.repository_name} " \
        "reason=payload_mismatch stored_keys=#{push_event.payload.keys.sort.join(',')} incoming_keys=#{incoming_event.keys.sort.join(',')}"
      )
      { processed: 0, existing: 0, skipped: 0, ignored: 0, deferred: 0, conflicted: 1 }
    end

    def backfill_existing_event!(push_event, event)
      attributes = normalized_attributes(event)
      backfilled_attributes = attributes.select do |key, value|
        push_event.public_send(key).blank? && value.present?
      end
      return if backfilled_attributes.empty?

      push_event.update!(backfilled_attributes)
      Rails.logger.info("[ingest] backfilled event_id=#{push_event.github_event_id} fields=#{backfilled_attributes.keys.join(',')}")
    end

    class MalformedPayloadError < StandardError; end
  end
end
