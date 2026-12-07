module WarpEngine
  module Feeds
    class Sync
      # Reads and writes the sync log (WarpEngine::Feeds::Sync::Event): writes a line
      # while the events are on (WarpEngine::Feeds::Sync::Configuration#events?), finds
      # the newest line of a software and prunes the old ones.
      #
      #   EventRepository.log(direction: "inbound", status: "skipped", sync_peer: peer)
      #   EventRepository.log_release(release, direction: "outbound", status: "queued", sync_peer: peer)
      class EventRepository < ApplicationRepository
        # Returns WarpEngine::Feeds::Sync::Event.
        def self.model = Event

        # Returns the relation of every line.
        def all = scope

        # Creates a line from +attributes+ when the events are on. Returns it,
        # or +nil+ when they are off. Raises ActiveRecord::RecordInvalid.
        def log(**attributes)
          return nil unless Sync.config.events?

          scope.create!(attributes)
        end

        # Creates a line about the WarpEngine::Catalog::Release +release+ (its
        # id, software id and name, platform and version filled in) from
        # +attributes+, like #log. Returns it, or +nil+ when the events are off.
        def log_release(release, **attributes)
          log(**attributes, release_id: release.id, software_id: release.software_id, software_name: release.software&.name,
                            platform: release.software&.platform, version: release.version)
        end

        # Returns the relation of the +failed+ lines written since +time+.
        def failed_since(time) = scope.failed.where(created_at: time..)

        # Returns +true+ while an images push of +software+ to +peer+ is queued.
        def images_queued?(software, peer)
          scope.exists?(sync_peer_id: peer.id, software_id: software.id, step: "images", status: "queued")
        end

        # Returns the newest line of +software+ with +peer+ in +direction+
        # (+outbound+ or +inbound+), or +nil+.
        def newest(software, peer, direction)
          scope.where(software_id: software.id, sync_peer_id: peer.id, direction: direction).recent.first
        end

        # Deletes the lines written before +time+. Returns how many.
        def prune_older_than(time) = scope.where(created_at: ...time).delete_all
      end
    end
  end
end
