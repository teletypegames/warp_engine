module WarpEngine
  module Feeds
    class Sync
      # Background job that asks one sync peer to remove a release, or a whole
      # software, it got from this engine, through
      # WarpEngine::Feeds::Sync::PushService#push_removal. Queued by
      # WarpEngine::Feeds::Sync::SyncService#dispatch_removal after a soft delete; a peer that
      # does not answer is tried again like WarpEngine::Feeds::Sync::PushJob.
      class RemovalJob < ApplicationJob
        queue_as :default

        retry_on Transport::Unreachable, wait: :polynomially_longer, attempts: 5 do |job, error|
          Rails.logger.warn("[WarpEngine::Feeds::Sync] gave up on removal #{job.arguments.first(3).inspect}: #{error.message}")
        end

        # Asks the peer +sync_peer_id+ to remove the release +version+ of the
        # software +name+ (the software when +version+ is +nil+), logging on the
        # WarpEngine::Feeds::Sync::Event +event_id+ (when the events are on). A peer gone
        # in the meantime marks the event +skipped+.
        def perform(sync_peer_id, name, version = nil, event_id = nil)
          event = event_id && EventRepository.find_by(id: event_id)
          peer = PeerRepository.find_kept_by_id(sync_peer_id)
          return event&.update!(status: "skipped", message: "the peer is gone") if peer.nil?

          PushService.new.push_removal(peer, name: name, version: version, event: event, attempt: executions)
        end
      end
    end
  end
end
