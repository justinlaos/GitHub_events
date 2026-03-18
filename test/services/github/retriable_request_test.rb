require "test_helper"
require "stringio"

module Github
  class RetriableRequestTest < ActiveSupport::TestCase
    FakeResponse = Struct.new(:code, :headers) do
      def [](key)
        headers[key]
      end
    end

    test "retries transient failures with backoff and logs each retry" do
      attempts = 0
      sleep_calls = []
      log_output = StringIO.new
      logger = ActiveSupport::Logger.new(log_output)

      result = Github::RetriableRequest.call(
        context: "test_request",
        logger: logger,
        sleep_handler: ->(seconds) { sleep_calls << seconds },
        max_attempts: 3
      ) do
        attempts += 1
        raise Net::ReadTimeout if attempts < 3

        :ok
      end

      assert_equal :ok, result
      assert_equal 3, attempts
      assert_equal [1, 2], sleep_calls
      assert_includes log_output.string, "retrying context=test_request attempt=2"
      assert_includes log_output.string, "retrying context=test_request attempt=3"
    end

    test "uses rate limit headers to determine retry delay" do
      attempts = 0
      sleep_calls = []
      log_output = StringIO.new
      logger = ActiveSupport::Logger.new(log_output)

      result = Github::RetriableRequest.call(
        context: "rate_limited_request",
        logger: logger,
        sleep_handler: ->(seconds) { sleep_calls << seconds },
        max_attempts: 2
      ) do
        attempts += 1
        attempts == 1 ? FakeResponse.new("429", { "retry-after" => "5", "x-ratelimit-remaining" => "0" }) : :ok
      end

      assert_equal :ok, result
      assert_equal [5], sleep_calls
      assert_includes log_output.string, "reason=rate_limit"
    end
  end
end
