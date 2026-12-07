module WarpEngine
  module Feeds
    class Sync
      # Background job that sends one software's gallery to one sync peer
      # through WarpEngine::Feeds::Sync::PushService#push_images. Queued by
      # WarpEngine::Feeds::Sync::SyncService#dispatch_images after the images changed, a few
      # seconds later so a run of changes goes as one; a peer that does not
      # answer is tried again like WarpEngine::Feeds::Sync::PushJob.
      class ImagesJob < ApplicationJob
        queue_as :default

        retry_on Transport::Unreachable, wait: :polynomially_longer, attempts: 5 do |job, error|
          Rails.logger.warn("[WarpEngine::Feeds::Sync] gave up on images #{job.arguments.first(2).inspect}: #{error.message}")
        end

        # Sends the gallery of the kept software +software_id+ to the peer
        # +sync_peer_id+, logging on the WarpEngine::Feeds::Sync::Event +event_id+ (when
        # the events are on). A software or peer gone in the meantime marks the
        # event +skipped+.
        def perform(software_id, sync_peer_id, event_id = nil)
          event = event_id && EventRepository.find_by(id: event_id)
          software = Catalog::SoftwareRepository.find_kept_by_id(software_id)
          peer = PeerRepository.find_kept_by_id(sync_peer_id)
          return event&.update!(status: "skipped", message: "the software or the peer is gone") if software.nil? || peer.nil?

          PushService.new.push_images(software, peer, event: event, attempt: executions)
        end
      end
    end
  end
end
