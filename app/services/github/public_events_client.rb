require "json"
require "net/http"

module Github
  class PublicEventsClient
    API_URL = URI("https://api.github.com/events")
    API_VERSION = "2022-11-28"

    def initialize(logger: Rails.logger, sleep_handler: Kernel.method(:sleep))
      @logger = logger
      @sleep_handler = sleep_handler
    end

    def fetch_events
      response = Github::RetriableRequest.call(
        context: "public_events",
        logger: logger,
        sleep_handler: sleep_handler
      ) do
        Net::HTTP.start(API_URL.host, API_URL.port, use_ssl: true) do |http|
          http.request(request)
        end
      end

      return JSON.parse(response.body) if response.is_a?(Net::HTTPSuccess)

      raise Error, "GitHub API request failed with status #{response.code}"
    end

    private

    attr_reader :logger, :sleep_handler

    def request
      Net::HTTP::Get.new(API_URL).tap do |http_request|
        http_request["Accept"] = "application/vnd.github+json"
        http_request["User-Agent"] = "github_events/#{Rails.env}"
        http_request["X-GitHub-Api-Version"] = API_VERSION
      end
    end

    class Error < StandardError; end
  end
end
