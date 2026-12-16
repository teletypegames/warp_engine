module WarpEngine
  module Feeds
    # The shared gate of the receiving feeds (WarpEngine::Feeds::Receiving).
    # Every request a receiving feed takes first passes the type's own
    # authentication (a sync token, an HTTP Signature, a fork read back
    # through the catalog API), then this gate, then the type's service:
    #
    # 1. blocked domains, on the public feeds (forks, ActivityPub): the
    #    host's +blocked_domains+, the ActivityPub settings' list and the
    #    domain blocks of HailingFrequencies (HailingFrequencies::Block), one list for all of them;
    # 2. a rate limit per sender (Guard#over_limit?);
    # 3. moderation, which stays with the type (a fork starts +pending+).
    #
    # The trusted sync feed takes known peers with a token only, so the
    # domain list does not apply to it.
    module Inbound
      module_function

      # Returns the blocked domains: WarpEngine::Configuration#blocked_domains,
      # the ActivityPub settings' +blocked_domains+ and the
      # domain blocks of HailingFrequencies (HailingFrequencies::Block), downcased, without repeats.
      def blocked_domains
        (Array(WarpEngine.config.blocked_domains) + Array(WarpEngine.config.activity_pub.blocked_domains) +
          WarpEngine::Feeds::ActivityPub::BlockedDomainRepository.domains).map { |name| name.to_s.downcase }.reject(&:empty?).uniq
      end

      # Returns +true+ when +domain+ or a parent domain of it is in
      # #blocked_domains; +false+ for a blank one.
      def blocked?(domain)
        name = domain.to_s.downcase
        return false if name.empty?

        blocked_domains.any? { |blocked| name == blocked || name.end_with?(".#{blocked}") }
      end

      # Returns the host of +url+, downcased, or +nil+ when it does not parse.
      def host_of(url)
        URI.parse(url.to_s).host&.downcase
      rescue URI::InvalidURIError
        nil
      end

      # The gate one receiving feed's requests pass.
      class Guard
        # The cache the rate limits count in.
        attr_reader :cache

        # [cache] where the counts live, by default Rails.cache
        def initialize(cache: Rails.cache)
          @cache = cache
        end

        # Returns +true+ when +domain+ is blocked (Inbound.blocked?).
        def blocked?(domain) = Inbound.blocked?(domain)

        # Counts one request of +sender+ under +scope+ in the current window
        # of +period+ seconds and returns +true+ when the count passes
        # +limit+; never for a blank sender or a +limit+ of 0 or less.
        def over_limit?(scope, sender, limit:, period:)
          return false if sender.blank? || limit.to_i <= 0

          key = "warp_engine/#{scope}/#{sender}/#{Time.current.to_i / period.to_i}"
          count = cache.increment(key, 1, expires_in: period.to_i * 2) || (cache.write(key, 1, expires_in: period.to_i * 2) && 1)
          count.to_i > limit.to_i
        end
      end
    end
  end
end
