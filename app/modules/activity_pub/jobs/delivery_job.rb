module WarpEngine
  module ActivityPub
    # Background job that sends one WarpEngine::ActivityPub::Delivery
    # (WarpEngine::ActivityPub::DeliveryService#deliver). Queued for every inbox
    # of every activity; an inbox that does not answer, or answers 429 or a
    # 5xx, is tried again, six times in all with a growing wait, then the
    # delivery stays +failed+.
    class DeliveryJob < ApplicationJob
      queue_as :default

      retry_on DeliveryService::Retry, wait: :polynomially_longer, attempts: 6 do |job, error|
        Rails.logger.warn("[WarpEngine::ActivityPub] gave up on delivery #{job.arguments.first}: #{error.message}")
      end

      # Sends the delivery +delivery_id+; nothing when it is gone.
      def perform(delivery_id)
        delivery = DeliveryRepository.find_by(id: delivery_id)
        DeliveryService.new.deliver(delivery) if delivery
      end
    end
  end
end
