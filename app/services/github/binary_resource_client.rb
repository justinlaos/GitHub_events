require "net/http"
require "pathname"
require "uri"

module Github
  class BinaryResourceClient
    FIXTURE_SCHEME = "fixture"
    FIXTURE_ROOT = Rails.root.join("test/fixtures/github_api")

    Response = Struct.new(:body, :content_type, :source_url, keyword_init: true)

    def initialize(logger: Rails.logger, sleep_handler: Kernel.method(:sleep))
      @logger = logger
      @sleep_handler = sleep_handler
    end

    def fetch(url)
      uri = URI.parse(url)
      return fixture_response(uri, url) if uri.scheme == FIXTURE_SCHEME

      response = Github::RetriableRequest.call(
        context: "binary_resource url=#{url}",
        logger: logger,
        sleep_handler: sleep_handler
      ) do
        Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https") do |http|
          http.request(request(uri))
        end
      end

      return Response.new(body: response.body, content_type: response["content-type"], source_url: url) if response.is_a?(Net::HTTPSuccess)

      raise Github::ResourceClient::Error, "GitHub binary resource request failed with status #{response.code}"
    end

    private

    attr_reader :logger, :sleep_handler

    def request(uri)
      Net::HTTP::Get.new(uri).tap do |http_request|
        http_request["User-Agent"] = "github_events/#{Rails.env}"
      end
    end

    def fixture_response(uri, url)
      path = fixture_path_for(uri)
      Response.new(
        body: path.binread,
        content_type: Rack::Mime.mime_type(path.extname, "application/octet-stream"),
        source_url: url
      )
    end

    def fixture_path_for(uri)
      relative_path = [uri.host, uri.path.delete_prefix("/")].reject(&:blank?).join("/")
      FIXTURE_ROOT.join(relative_path)
    end
  end
end
