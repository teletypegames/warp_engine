module WarpEngine
  module Feeds
    # Reads and writes the general delivery log (WarpEngine::Feeds::FeedDelivery).
    #
    #   FeedDeliveryRepository.for_feed("forks").order(created_at: :desc)
    #   FeedDeliveryRepository.create!(feed_key: "forks", recipient: url)
    class FeedDeliveryRepository < ApplicationRepository
      # Returns WarpEngine::Feeds::FeedDelivery.
      def self.model = FeedDelivery

      # Returns the relation of the lines of the feed +feed_key+.
      def for_feed(feed_key) = scope.where(feed_key: feed_key)

      # Removes the lines of +feed_key+ created before +time+, except the
      # +pending+ ones. Returns how many it removed.
      def prune_before(feed_key, time) = for_feed(feed_key).where.not(status: "pending").where(created_at: ...time).delete_all

      # Returns the +pending+ lines of +feed_key+, newest first; only those of
      # +software_id+ when given.
      def pending(feed_key, software_id: nil)
        relation = for_feed(feed_key).where(status: "pending")
        relation = relation.where(software_id: software_id) if software_id
        relation.order(created_at: :desc, id: :desc)
      end

      # Returns the newest +limit+ lines of +software_id+ on +feed_key+, newest first.
      def recent_for_software(feed_key, software_id, limit: 5)
        for_feed(feed_key).where(software_id: software_id).order(created_at: :desc, id: :desc).limit(limit)
      end

      # Returns the +pending+ lines of +feed_key+ as a Hash of software id to
      # the newest one.
      def pending_by_software(feed_key) = pending(feed_key).to_a.uniq(&:software_id).index_by(&:software_id) # steep:ignore BlockTypeMismatch

      # Marks the +pending+ lines of +software_id+ on +feed_key+ but +except_id+
      # as +skipped+ with +message+. Returns how many it changed.
      def skip_pending(feed_key, software_id, except_id: nil, message:)
        relation = pending(feed_key, software_id: software_id)
        relation = relation.where.not(id: except_id) if except_id
        relation.update_all(status: "skipped", message: message.to_s[0, 512], updated_at: Time.current)
      end
    end
  end
end
