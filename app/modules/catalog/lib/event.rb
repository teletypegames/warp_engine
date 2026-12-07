module WarpEngine
  module Catalog
    # One change of the catalog as the feeds see it (WarpEngine::Feeds.dispatch):
    # the +kind+ (+:publish+, +:remove_release+, +:remove_software+ or
    # +:images+), the +software+ and the +release+ it is about (+nil+ where the
    # kind has none), the removed +record+, the +platform+ of a publish and the
    # +origin+ of the change (+:ci+ for what was published or changed here,
    # +:sync+ for what came from a sync peer, +:remote+ for what another
    # engine announced). Built from the engine's ActiveSupport::Notifications
    # by ::from_notification.
    Event = ::Data.define(:kind, :software, :release, :record, :platform, :origin) do
      # The notifications an event is built from.
      const_set(:NOTIFICATIONS, %w[warp_engine.publish warp_engine.remove warp_engine.software_images].freeze)

      # The origins a change may have.
      const_set(:ORIGINS, %w[ci sync remote].freeze)

      # Returns the event of the notification +name+ with +payload+, or +nil+
      # when the payload names nothing an event is about (a removal of another
      # record, images of a software that is gone).
      def self.from_notification(name, payload)
        case name
        when "warp_engine.publish" then publish(payload)
        when "warp_engine.remove" then removal(payload[:record])
        when "warp_engine.software_images" then images(payload)
        end
      end

      # Returns the +:publish+ event of a <tt>warp_engine.publish</tt>
      # +payload+, or +nil+ when it carries no WarpEngine::Catalog::Release.
      def self.publish(payload)
        release = payload[:release]
        return nil unless release.is_a?(WarpEngine::Catalog::Release)

        new(kind: :publish, software: payload[:software] || release.software, release: release, record: release,
            platform: payload[:platform], origin: payload[:source].to_s == "sync" ? :sync : :ci)
      end

      # Returns the removal event of the soft-deleted +record+ (a
      # WarpEngine::Catalog::Release or WarpEngine::Catalog::Software), or +nil+ for another record.
      def self.removal(record)
        case record
        when WarpEngine::Catalog::Release
          new(kind: :remove_release, software: record.software, release: record, record: record, platform: nil, origin: :ci)
        when WarpEngine::Catalog::Software
          new(kind: :remove_software, software: record, release: nil, record: record, platform: nil, origin: :ci)
        end
      end

      # Returns the +:images+ event of a <tt>warp_engine.software_images</tt>
      # +payload+ (+software_id+, +origin+), or +nil+ when the software is gone.
      def self.images(payload)
        software = WarpEngine::Catalog::Software.kept.find_by(id: payload[:software_id])
        return nil if software.nil?

        new(kind: :images, software: software, release: nil, record: software, platform: nil,
            origin: payload[:origin].to_s == "sync" ? :sync : :ci)
      end
    end
  end
end
