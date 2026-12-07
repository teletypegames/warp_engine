module WarpEngine
  module Catalog
    # Background job that checks one software source
    # (WarpEngine::Catalog::SourceVerifyService#verify), or, without an id, every source
    # that is due (#verify_due). The engine queues it after a publish; the host
    # runs it without an id periodically (e.g. a Solid Queue recurring task).
    class SourceVerifyJob < ApplicationJob
      queue_as :default

      # Checks the WarpEngine::Catalog::SoftwareSource +source_id+, or every due source when +nil+.
      def perform(source_id = nil)
        service = SourceVerifyService.new
        if source_id
          service.verify(SoftwareSourceRepository.find_kept_by_id(source_id))
        else
          count = service.verify_due
          Rails.logger.info("[WarpEngine::Feeds::Forks] #{count} sources checked") if count.positive?
        end
      end
    end
  end
end
