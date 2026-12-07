module WarpEngine
  module Feeds
    class ActivityPub
      # Background job that reads the outbox of an engine this one just started
      # following and takes its release posts
      # (WarpEngine::Feeds::ActivityPub::RemoteService#backfill). Queued when the engine
      # accepts our +Follow+.
      class RemoteBackfillJob < ApplicationJob
        queue_as :default

        # Reads the outbox of the accepted WarpEngine::Feeds::ActivityPub::RemoteFollow +follow_id+ and logs how many releases it took.
        def perform(follow_id)
          follow = RemoteFollowRepository.find_accepted(follow_id)
          return if follow.nil?

          count = RemoteService.new.backfill(follow)
          Rails.logger.info("[WarpEngine::Feeds::ActivityPub] #{count} release(s) read from #{follow.actor_uri}")
        rescue Http::Failed => e
          follow&.update!(last_error: e.message.truncate(500))
        end
      end
    end
  end
end
