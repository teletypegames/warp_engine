module WarpEngine
  module Feeds
    class ActivityPub
      # Background job that hands a fediverse reply to one of the posts to the
      # host's Configuration#on_reply, so the inbox answers at once whatever
      # the host does with it. Queued by WarpEngine::Feeds::ActivityPub::InboxService.
      class ReplyJob < ApplicationJob
        queue_as :default

        # Calls the host's +on_reply+ with the WarpEngine::Feeds::ActivityPub::Reply of
        # +reply+ (the Hash of Reply#to_job). Does nothing when the host has
        # none. An error of the host's is logged, not retried.
        def perform(reply)
          handler = ActivityPub.config.on_reply
          return if handler.nil?

          handler.call(Reply.from_job(reply))
        rescue StandardError => e
          Rails.logger.warn("[warp_engine] activity_pub on_reply failed: #{e.class}: #{e.message}")
        end
      end
    end
  end
end
