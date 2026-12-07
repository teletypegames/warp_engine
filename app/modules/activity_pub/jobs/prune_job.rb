module WarpEngine
  module ActivityPub
    # Background job that deletes the ActivityPub delivery log lines older
    # than WarpEngine::ActivityPub::Configuration#delivery_retention_days
    # (WarpEngine::ActivityPub::CatalogService#prune_deliveries). The engine does not
    # schedule it: the host runs it periodically (e.g. a Solid Queue recurring task).
    class PruneJob < ApplicationJob
      queue_as :default

      # Deletes the old lines and logs how many.
      def perform
        count = WarpEngine::ActivityPub::CatalogService.new.prune_deliveries
        Rails.logger.info("[WarpEngine::ActivityPub] #{count} old deliveries deleted") if count.positive?
      end
    end
  end
end
