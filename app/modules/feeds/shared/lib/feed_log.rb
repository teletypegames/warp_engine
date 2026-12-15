require "json"

module WarpEngine
  module Feeds
    # Writes what a pushing feed does to the Rails log, one JSON object per
    # line after the feed type's mark (#mark), for a log collector (Loki) and
    # a dashboard. Every line has +event+, +at+ and +feed+ (the feed key):
    #
    # [+call+]     one HTTP call to the other side (WarpEngine::Feeds::Indie2go)
    # [+delivery+] one finished line of a delivery log: its +status+, the
    #              HTTP status, the message and what it was about
    #
    # No key or secret is ever written.
    #
    #   [warp_engine.indie2go] {"event":"call","at":"…","feed":"indie2go","endpoint":"/warp-engine/image","status":422,...}
    #   [warp_engine.sync] {"event":"delivery","at":"…","feed":"sync","recipient":"games.example","status":"failed",...}
    module FeedLog
      # The longest piece of the other side's answer it writes, in characters.
      ANSWER_LENGTH = 500

      module_function

      # Returns what the lines of the feed type +type+ start with:
      # <tt>[warp_engine.TYPE]</tt>. A log query filters on it.
      def mark(type) = "[warp_engine.#{type}]"

      # Writes the line +event+ of the feed type +type+ with +fields+ (a
      # Hash; +nil+ values are left out) at +info+ level. Returns +nil+.
      def write(type, event, fields)
        Rails.logger.info("#{mark(type)} #{JSON.generate({ event: event, at: Time.current.utc.iso8601(3) }.merge(fields.compact))}")
        nil
      end

      # Writes the +delivery+ line of the delivery-log line +line+ (a
      # WarpEngine::Feeds::FeedDelivery or anything with the same readers)
      # of the feed type +type+, with +fields+ besides. Returns +nil+.
      def delivery(type, line, **fields)
        write(type, "delivery", { feed: line.feed_key, delivery_id: line.id, delivery_event: line.event, recipient: line.recipient,
                                  subject: line.subject, software_id: line.software_id, status: line.status, http_status: line.http_status,
                                  message: line.message }.merge(fields))
      end

      # Returns the key of the feed that exists once (WarpEngine::Feeds::SINGLETONS)
      # of the type +type+: the one its +feed+ line names, else +type+.
      def singleton_key(type) = WarpEngine.config.singleton_feeds.dig(type.to_s, :key) || type.to_s

      # Returns +text+ cut to ANSWER_LENGTH characters, or +nil+ when blank.
      def excerpt(text) = text.to_s.strip.presence&.slice(0, ANSWER_LENGTH)
    end
  end
end
