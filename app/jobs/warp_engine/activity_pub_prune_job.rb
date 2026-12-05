module WarpEngine
  # Background job that deletes the ActivityPub delivery log lines older
  # than WarpEngine::ActivityPub::Configuration#delivery_retention_days
  # (WarpEngine::ActivityPubService#prune_deliveries). The engine does not
  # schedule it: the host runs it periodically (e.g. a Solid Queue recurring task).
  class ActivityPubPruneJob < ApplicationJob
    queue_as :default

    # Deletes the old lines and logs how many.
    def perform
      count = WarpEngine::ActivityPubService.new.prune_deliveries
      Rails.logger.info("[WarpEngine::ActivityPub] #{count} old deliveries deleted") if count.positive?
    end
  end
end
