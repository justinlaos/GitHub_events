require "json"
require "net/http"
require "pathname"
require "uri"

module Github
  class ResourceClient
    API_VERSION = "2022-11-28"
    FIXTURE_SCHEME = "fixture"
    FIXTURE_ROOT = Rails.root.join("test/fixtures/github_api")

    def initialize(logger: Rails.logger, sleep_handler: Kernel.method(:sleep))
      @logger = logger
      @sleep_handler = sleep_handler
    end

    def fetch_resource(url)
      uri = URI.parse(url)
      return JSON.parse(fixture_path_for(uri).read) if uri.scheme == FIXTURE_SCHEME

      response = Github::RetriableRequest.call(
        context: "resource url=#{url}",
        logger: logger,
        sleep_handler: sleep_handler
      ) do
        Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https") do |http|
          http.request(request(uri))
        end
      end

      return JSON.parse(response.body) if response.is_a?(Net::HTTPSuccess)

      raise Error, "GitHub resource request failed with status #{response.code}"
    end

    private

    attr_reader :logger, :sleep_handler

    def request(uri)
      Net::HTTP::Get.new(uri).tap do |http_request|
        http_request["Accept"] = "application/vnd.github+json"
        http_request["User-Agent"] = "github_events/#{Rails.env}"
        http_request["X-GitHub-Api-Version"] = API_VERSION
      end
    end

    def fixture_path_for(uri)
      relative_path = [uri.host, uri.path.delete_prefix("/")].reject(&:blank?).join("/")
      FIXTURE_ROOT.join("#{relative_path}.json")
    end

    class Error < StandardError; end
  end
end
