require "json"
require "pathname"

module Github
  class FileEventsClient
    def initialize(path:)
      @path = Pathname.new(path)
    end

    def fetch_events
      JSON.parse(@path.read)
    end
  end
end
