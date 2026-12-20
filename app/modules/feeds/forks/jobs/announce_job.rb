module WarpEngine
  module Feeds
    class Forks
      # Background job that tells the parent engine about a published fork
      # (WarpEngine::Feeds::Forks::ForkService#announce). Queued after every publish of a fork
      # while WarpEngine::Feeds::Forks.announce? holds; retried on network errors.
      class AnnounceJob < ApplicationJob
        queue_as :default

        retry_on Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNREFUSED, SocketError, wait: 5.minutes, attempts: 3

        # Announces the kept WarpEngine::Catalog::Software +software_id+, logs the answer and
        # finishes the WarpEngine::Feeds::FeedDelivery +delivery_id+ (when given): +succeeded+
        # on a 2xx, +failed+ on another status, +skipped+ when nothing was sent.
        def perform(software_id, delivery_id = nil)
          delivery = delivery_id && Feeds::FeedDeliveryRepository.find_by(id: delivery_id)
          delivery.update!(attempts: delivery.attempts + 1) if delivery
          software = Catalog::SoftwareRepository.find_kept_by_id(software_id)
          status = software && ForkService.new.announce(software)
          outcome = record(delivery, status)
          FeedLog.write(Forks.type_name, "delivery", feed: delivery&.feed_key || FeedLog.singleton_key(Forks.type_name), delivery_id: delivery&.id,
                                                     delivery_event: "publish", recipient: software&.fork_of_engine, subject: software&.name,
                                                     software_id: software_id, status: outcome, http_status: status)
        end

        private

        def record(delivery, status)
          outcome = if status.nil? then "skipped"
          elsif status.to_i.between?(200, 299) then "succeeded"
          else "failed"
          end
          delivery&.update!(status: outcome, http_status: status, message: status.nil? ? "nothing was sent" : nil)
          outcome
        end
      end
    end
  end
end
