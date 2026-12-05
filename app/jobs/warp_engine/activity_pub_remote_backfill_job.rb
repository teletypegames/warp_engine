module WarpEngine
  # Background job that reads the outbox of an engine this one just started
  # following and takes its release posts
  # (WarpEngine::ActivityPubRemoteService#backfill). Queued when the engine
  # accepts our +Follow+.
  class ActivityPubRemoteBackfillJob < ApplicationJob
    queue_as :default

    # Reads the outbox of the accepted WarpEngine::ApRemoteFollow +follow_id+ and logs how many releases it took.
    def perform(follow_id)
      follow = WarpEngine::ApRemoteFollow.accepted.find_by(id: follow_id)
      return if follow.nil?

      count = WarpEngine::ActivityPubRemoteService.new.backfill(follow)
      Rails.logger.info("[WarpEngine::ActivityPub] #{count} release(s) read from #{follow.actor_uri}")
    rescue WarpEngine::ActivityPub::Http::Failed => e
      follow&.update!(last_error: e.message.truncate(500))
    end
  end
end
