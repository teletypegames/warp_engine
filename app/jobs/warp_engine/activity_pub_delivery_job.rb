module WarpEngine
  # Background job that sends one WarpEngine::ApDelivery
  # (WarpEngine::ActivityPubDeliveryService#deliver). Queued for every inbox
  # of every activity; an inbox that does not answer, or answers 429 or a
  # 5xx, is tried again, six times in all with a growing wait, then the
  # delivery stays +failed+.
  class ActivityPubDeliveryJob < ApplicationJob
    queue_as :default

    retry_on ActivityPubDeliveryService::Retry, wait: :polynomially_longer, attempts: 6 do |job, error|
      Rails.logger.warn("[WarpEngine::ActivityPub] gave up on delivery #{job.arguments.first}: #{error.message}")
    end

    # Sends the delivery +delivery_id+; nothing when it is gone.
    def perform(delivery_id)
      delivery = WarpEngine::ApDelivery.find_by(id: delivery_id)
      WarpEngine::ActivityPubDeliveryService.new.deliver(delivery) if delivery
    end
  end
end
