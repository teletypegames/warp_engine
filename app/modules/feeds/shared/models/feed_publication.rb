module WarpEngine
  module Feeds
    # What a publishing feed has put up at its recipient for one software
    # (table +feed_publications+): the +release+ and +version+ last sent, the
    # recipient's own +remote_id+, page (+remote_url+) and +remote_status+,
    # and when it was +published_at+. One row per feed and software; it
    # outlives the delivery log (WarpEngine::Feeds::FeedDelivery).
    class FeedPublication < ApplicationRecord
      self.table_name = "feed_publications"

      belongs_to :software, class_name: "WarpEngine::Catalog::Software"
      belongs_to :release, optional: true, class_name: "WarpEngine::Catalog::Release"

      validates :feed_key, presence: true
    end
  end
end
