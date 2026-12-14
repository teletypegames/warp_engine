require "json"

module WarpEngine
  module Feeds
    class PartnerStore
      # Writes what a partner store feed does to the Rails log, one JSON
      # object per line after the MARK, for a log collector (Loki) and a
      # dashboard: +partner_call+ for every HTTP call of the partner API (the
      # endpoint, the ids, the HTTP status, the partner's error, the time) and
      # +partner_delivery+ for every finished line of the delivery log. The
      # API key is never written.
      #
      #   [warp_engine.partner_store] {"event":"partner_call","feed":"indie2go","endpoint":"/warp-engine/image","status":422,...}
      module CallLog
        # What every line starts with; a log query filters on it.
        MARK = "[warp_engine.partner_store]".freeze

        # The longest piece of a partner's answer it writes, in characters.
        ANSWER_LENGTH = 500

        module_function

        # Writes the line +event+ with +fields+ (a Hash; +nil+ values are left
        # out) at +info+ level. Returns +nil+.
        def write(event, fields)
          Rails.logger.info("#{MARK} #{JSON.generate({ event: event, at: Time.current.utc.iso8601(3) }.merge(fields.compact))}")
          nil
        end

        # Returns +text+ cut to ANSWER_LENGTH characters, or +nil+ when blank.
        def excerpt(text) = text.to_s.strip.presence&.slice(0, ANSWER_LENGTH)
      end
    end
  end
end
