require "test_helper"
require "ostruct"
require "stringio"

module Ingestion
  class PollerTest < ActiveSupport::TestCase
    class FakeRunner
      def initialize(results)
        @results = results
      end

      def call
        result = @results.shift
        raise result if result.is_a?(Exception)

        result
      end
    end

    test "backs off after failures instead of crashing the poll loop" do
      sleep_calls = []
      log_output = StringIO.new
      logger = ActiveSupport::Logger.new(log_output)
      runner = FakeRunner.new([
        RuntimeError.new("temporary failure"),
        RuntimeError.new("temporary failure"),
        OpenStruct.new(id: 7, records_processed: 2)
      ])

      Ingestion::Poller.new(
        interval: 0,
        runner: runner,
        logger: logger,
        sleep_handler: ->(seconds) { sleep_calls << seconds }
      ).call(iterations: 3)

      assert_equal [1, 2], sleep_calls
      assert_includes log_output.string, "poll_failure consecutive_failures=1"
      assert_includes log_output.string, "poll_failure consecutive_failures=2"
      assert_includes log_output.string, "poll_success run_id=7 records=2"
    end

    test "treats skipped runs as non-failures" do
      sleep_calls = []
      log_output = StringIO.new
      logger = ActiveSupport::Logger.new(log_output)
      runner = FakeRunner.new([
        Ingestion::Run::SkippedRun.new(
          status: "skipped",
          records_processed: 0,
          message: "another ingestion run is already active"
        ),
        OpenStruct.new(id: 8, status: "completed", records_processed: 1)
      ])

      Ingestion::Poller.new(
        interval: 0,
        runner: runner,
        logger: logger,
        sleep_handler: ->(seconds) { sleep_calls << seconds }
      ).call(iterations: 2)

      assert_equal [0], sleep_calls
      assert_includes log_output.string, "poll_skip reason=another ingestion run is already active"
      assert_includes log_output.string, "poll_success run_id=8 records=1"
    end
  end
end
