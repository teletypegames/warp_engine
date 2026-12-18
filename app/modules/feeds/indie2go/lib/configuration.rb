module WarpEngine
  module Feeds
    class Indie2go
      # The Indie 2 Go settings of the host, set in the block of its
      # <tt>feed :indie2go, type: :indie2go</tt> line
      # (WarpEngine::Configuration::Indie2goDSL) and read through
      # WarpEngine::Feeds::Indie2go.config. Without an API key the feed is off.
      class Configuration
        # [base_url]         the store's address (default +nil+: WarpEngine::Feeds::Indie2go::DEFAULT_BASE_URL)
        # [api_key]          the upload key of the store (default +nil+: the feed is off)
        # [ready_platforms]  platform name to the form its web build is sent in,
        #                    WarpEngine::Feeds::Indie2go::BUNDLES (default empty)
        # [targets]          the targets it sends, WarpEngine::Feeds::Indie2go::TARGETS (default empty: all)
        # [allowed_tags]     <tt>tag:value</tt> pairs a title must have to go (default empty)
        # [denied_tags]      <tt>tag:value</tt> pairs that keep a title out (default empty)
        # [publish]          +auto+ or +manual+ (default +nil+: +auto+, WarpEngine::Feeds::Publishing)
        # [catalog_url]      a software's page here, with <tt>%{name}</tt> (default +nil+: the site URL's)
        # [picture_min_size] the smallest picture the store takes, <tt>[width, height]</tt> (default +nil+)
        attr_accessor :base_url, :api_key, :ready_platforms, :targets, :allowed_tags, :denied_tags, :publish, :catalog_url, :picture_min_size

        # Sets the defaults.
        def initialize
          @base_url         = nil
          @api_key          = nil
          @ready_platforms  = {}
          @targets          = []
          @allowed_tags     = []
          @denied_tags      = []
          @publish          = nil
          @catalog_url      = nil
          @picture_min_size = nil
        end

        # Returns the settings as the options of the feed
        # (WarpEngine::Feeds::Base#options), the unset ones left out.
        def to_options
          { base_url: base_url, api_key: api_key, ready_platforms: ready_platforms, targets: targets, allowed_tags: allowed_tags, denied_tags: denied_tags,
            publish: publish, catalog_url: catalog_url, picture_min_size: picture_min_size }.compact
        end

        # Returns the warnings worth logging: the feed is configured but
        # has no API key. The settings themselves are checked by
        # WarpEngine::Feeds::Indie2go#validate!.
        def validate!
          WarpEngine.config.singleton_feeds.key?(Indie2go.type_name) && api_key.blank? ? [ "indie2go: no api_key is set, so nothing is sent" ] : []
        end
      end
    end
  end
end
