require "zlib"

module Ingestion
  class Lease
    def initialize(connection: ActiveRecord::Base.connection)
      @connection = connection
    end

    def acquire(source:)
      result = advisory_lock_sql("pg_try_advisory_lock", source)
      result == true || result.to_s == "t" || result.to_s == "1"
    end

    def release(source:)
      advisory_lock_sql("pg_advisory_unlock", source)
    end

    private

    attr_reader :connection

    def advisory_lock_sql(function_name, source)
      connection.select_value("SELECT #{function_name}(#{lock_key(source)})")
    end

    def lock_key(source)
      Zlib.crc32("ingestion:#{source}")
    end
  end
end
