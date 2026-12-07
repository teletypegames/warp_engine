module WarpEngine
  module Sync
    # Background job that sends one software's gallery to one sync peer
    # through WarpEngine::Sync::PushService#push_images. Queued by
    # WarpEngine::Sync::SyncService#dispatch_images after the images changed, a few
    # seconds later so a run of changes goes as one; a peer that does not
    # answer is tried again like WarpEngine::Sync::PushJob.
    class ImagesJob < ApplicationJob
      queue_as :default

      retry_on Sync::Transport::Unreachable, wait: :polynomially_longer, attempts: 5 do |job, error|
        Rails.logger.warn("[WarpEngine::Sync] gave up on images #{job.arguments.first(2).inspect}: #{error.message}")
      end

      # Sends the gallery of the kept software +software_id+ to the peer
      # +sync_peer_id+, logging on the WarpEngine::Sync::Event +event_id+ (when
      # the events are on). A software or peer gone in the meantime marks the
      # event +skipped+.
      def perform(software_id, sync_peer_id, event_id = nil)
        event = event_id && WarpEngine::Sync::Event.find_by(id: event_id)
        software = WarpEngine::Catalog::Software.kept.find_by(id: software_id)
        peer = WarpEngine::Sync::Peer.kept.find_by(id: sync_peer_id)
        return event&.update!(status: "skipped", message: "the software or the peer is gone") if software.nil? || peer.nil?

        WarpEngine::Sync::PushService.new.push_images(software, peer, event: event, attempt: executions)
      end
    end
  end
end
