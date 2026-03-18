require "socket"
require "timeout"

module Github
  class RetriableRequest
    RETRYABLE_ERRORS = [
      EOFError,
      Errno::ECONNRESET,
      Errno::ETIMEDOUT,
      Net::OpenTimeout,
      Net::ReadTimeout,
      SocketError,
      Timeout::Error,
      TransientError
    ].freeze

    RETRYABLE_STATUS_CODES = [408, 429, 500, 502, 503, 504].freeze

    def self.call(context:, logger: Rails.logger, sleep_handler: Kernel.method(:sleep), max_attempts: 3)
      attempt = 1

      begin
        result = yield(attempt)

        error = response_error(result)
        raise error if error

        result
      rescue *RETRYABLE_ERRORS => error
        logger.error(
          "[github] request_failed context=#{context} attempt=#{attempt} error=#{error.class} message=#{error.message}"
        )

        raise if attempt >= max_attempts

        delay = retry_delay(error, attempt, result)
        logger.warn(
          "[github] retrying context=#{context} attempt=#{attempt + 1} sleep=#{delay}s reason=#{retry_reason(error)}"
        )
        sleep_handler.call(delay)
        attempt += 1
        retry
      end
    end

    def self.response_error(result)
      return unless result.respond_to?(:code)

      status = result.code.to_i
      return unless RETRYABLE_STATUS_CODES.include?(status)

      if status == 429 || result["x-ratelimit-remaining"].to_s == "0"
        RateLimitedError.new("rate_limited status=#{status}", retry_after: rate_limit_delay(result))
      else
        TransientError.new("transient status=#{status}")
      end
    end

    def self.retry_delay(error, attempt, result)
      return error.retry_after if error.respond_to?(:retry_after) && error.retry_after.present?
      if result
        delay = rate_limit_delay(result)
        return delay if delay
      end

      2**(attempt - 1)
    end

    def self.rate_limit_delay(result)
      retry_after = result["retry-after"].presence
      return retry_after.to_i if retry_after

      reset_at = result["x-ratelimit-reset"].presence
      return unless reset_at

      [reset_at.to_i - Time.now.to_i, 1].max
    end

    def self.retry_reason(error)
      error.is_a?(RateLimitedError) ? "rate_limit" : "transient_error"
    end

    private_class_method :response_error, :retry_delay, :rate_limit_delay, :retry_reason
  end
end
