module WarpEngine
  # Background job that tells the parent engine about a published fork
  # (WarpEngine::ForkService#announce). Queued after every publish of a fork
  # while WarpEngine::Forks.announce? holds; retried on network errors.
  class ForkAnnounceJob < ApplicationJob
    queue_as :default

    retry_on Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNREFUSED, SocketError, wait: 5.minutes, attempts: 3

    # Announces the kept WarpEngine::Software +software_id+, logs the answer and
    # finishes the WarpEngine::FeedDelivery +delivery_id+ (when given): +succeeded+
    # on a 2xx, +failed+ on another status, +skipped+ when nothing was sent.
    def perform(software_id, delivery_id = nil)
      delivery = delivery_id && WarpEngine::FeedDelivery.find_by(id: delivery_id)
      delivery&.update!(attempts: delivery.attempts + 1)
      software = WarpEngine::Software.kept.find_by(id: software_id)
      status = software && WarpEngine::ForkService.new.announce(software)
      record(delivery, status)
      Rails.logger.info("[WarpEngine::Forks] announced #{software.name} to #{software.fork_of_engine}: HTTP #{status}") if status
    end

    private

    def record(delivery, status)
      return if delivery.nil?
      return delivery.update!(status: "skipped", message: "nothing was sent") if status.nil?

      delivery.update!(status: status.to_i.between?(200, 299) ? "succeeded" : "failed", http_status: status)
    end
  end
end
