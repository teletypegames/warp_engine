module WarpEngine
  module Feeds
    # The admin's settings of one feed (table +feed_settings+), over what the
    # configuration says: the +publish_mode+ of a publishing feed (+auto+ or
    # +manual+, WarpEngine::Feeds::Publishing; +nil+ keeps the configured one).
    class FeedSetting < ApplicationRecord
      self.table_name = "feed_settings"

      # The publish modes.
      PUBLISH_MODES = %w[auto manual].freeze

      validates :feed_key, presence: true
      validates :publish_mode, inclusion: { in: PUBLISH_MODES }, allow_nil: true
    end
  end
end
