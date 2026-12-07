module WarpEngine
  module ActivityPub
    # Sends one queued WarpEngine::ActivityPub::Delivery: posts its payload to its inbox,
    # signed by its actor (WarpEngine::ActivityPub::Http), and records the
    # answer on it.
    class DeliveryService
      # Raised when the other side may take it later: a network error, 429 or
      # a 5xx. WarpEngine::ActivityPub::DeliveryJob tries again.
      class Retry < WarpEngine::Error; end

      # Sends +delivery+ unless it succeeded already. Marks it +succeeded+ on a
      # 2xx, +failed+ otherwise (+skipped+ when its actor is gone or the
      # domain got blocked), counting the attempt. Returns the delivery.
      # Raises Retry for an answer worth trying again.
      def deliver(delivery)
        return delivery if delivery.succeeded?
        return skip(delivery, "the actor is gone") if delivery.ap_actor.nil? || delivery.ap_actor.private_key_pem.nil?
        return skip(delivery, "the domain is blocked") if WarpEngine::ActivityPub.blocked?(WarpEngine::ActivityPub.host_of(delivery.inbox))

        response = WarpEngine::ActivityPub::Http.post(delivery.inbox, delivery.payload, signer: delivery.ap_actor)
        record(delivery, response.status, response.body)
      rescue WarpEngine::ActivityPub::Http::Failed => e
        fail_with(delivery, nil, e.message)
        raise WarpEngine::ActivityPub::DeliveryService::Retry, e.message
      end

      # Queues +delivery+ again (resets it to +queued+). Returns the delivery.
      def retry(delivery)
        delivery.update!(status: "queued", message: nil)
        WarpEngine::ActivityPub::DeliveryJob.perform_later(delivery.id)
        delivery
      end

      private

      def record(delivery, status, body)
        if status.between?(200, 299)
          delivery.update!(status: "succeeded", http_status: status, message: nil, attempts: delivery.attempts + 1, delivered_at: Time.current)
          return delivery
        end

        fail_with(delivery, status, body.to_s.truncate(500))
        raise WarpEngine::ActivityPub::DeliveryService::Retry, "HTTP #{status} from #{delivery.inbox}" if status == 429 || status >= 500

        delivery
      end

      def fail_with(delivery, status, message)
        delivery.update!(status: "failed", http_status: status, message: message.to_s.truncate(500), attempts: delivery.attempts + 1)
      end

      def skip(delivery, message)
        delivery.update!(status: "skipped", message: message)
        delivery
      end
    end
  end
end
