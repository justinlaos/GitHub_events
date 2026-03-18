require "erb"
require "fileutils"
require "yaml"

module ObjectStorage
  class Client
    def initialize(root: configured_root)
      @root = Pathname.new(root)
    end

    def upload(key:, body:, content_type:)
      path = path_for(key)
      FileUtils.mkdir_p(path.dirname)
      path.binwrite(body)
    end

    def download(key)
      path_for(key).binread
    end

    def delete(key)
      path_for(key).delete if path_for(key).exist?
    end

    private

    attr_reader :root

    def path_for(key)
      root.join(key)
    end

    def configured_root
      storage_config.fetch(active_service_name).fetch("root")
    end

    def active_service_name
      Rails.application.config.active_storage.service.to_s
    end

    def storage_config
      @storage_config ||= YAML.safe_load(
        ERB.new(Rails.root.join("config/storage.yml").read).result,
        aliases: true
      )
    end
  end
end
