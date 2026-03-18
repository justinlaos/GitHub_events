require "set"

module Enrichment
  class FanoutBudget
    def initialize(limit:)
      @limit = limit
      @reserved_urls = Set.new
    end

    def reserve(urls)
      urls_to_reserve = urls.compact.uniq.reject { |url| @reserved_urls.include?(url) }
      return true if urls_to_reserve.empty?
      return false if @reserved_urls.size + urls_to_reserve.size > @limit

      @reserved_urls.merge(urls_to_reserve)
      true
    end

    def remaining
      [@limit - @reserved_urls.size, 0].max
    end
  end
end
