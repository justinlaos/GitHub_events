module Ingestion
  class Poller
    def initialize(interval:, runner: Ingestion::Run, logger: Rails.logger, sleep_handler: Kernel.method(:sleep))
      @interval = interval
      @runner = runner
      @logger = logger
      @sleep_handler = sleep_handler
    end

    def call(iterations: nil)
      completed_iterations = 0
      consecutive_failures = 0

      loop do
        begin
          run = runner.call
          if run.status == "skipped"
            logger.warn("[ingest] poll_skip reason=#{run.message}")
          else
            logger.info("[ingest] poll_success run_id=#{run.id} records=#{run.records_processed}")
          end
          consecutive_failures = 0
        rescue StandardError => error
          consecutive_failures += 1
          logger.error(
            "[ingest] poll_failure consecutive_failures=#{consecutive_failures} " \
            "error=#{error.class} message=#{error.message}"
          )
        ensure
          completed_iterations += 1
          break if iterations && completed_iterations >= iterations

          sleep_handler.call(delay_for(interval, consecutive_failures))
        end
      end
    end

    private

    attr_reader :interval, :runner, :logger, :sleep_handler

    def delay_for(base_interval, consecutive_failures)
      return base_interval if consecutive_failures.zero?

      [base_interval, 2**(consecutive_failures - 1)].max
    end
  end
end
