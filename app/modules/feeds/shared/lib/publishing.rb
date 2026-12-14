module WarpEngine
  module Feeds
    # The capability of a pushing feed (WarpEngine::Feeds::Pushing) that puts
    # titles up at a partner store and keeps track of them: what is up
    # (WarpEngine::Feeds::FeedPublication), a Publish page in the admin and the
    # Admin API to send titles by hand (WarpEngine::Feeds::PublishingService),
    # the metadata the partner asks for (+schema+, WarpEngine::Feeds::MetadataSchema)
    # and whether a publish goes out by itself or waits for the admin.
    #
    # Options it reads:
    #
    # [publish]     +auto+ (default: every admitted event goes out) or
    #               +manual+ (it waits as a +pending+ line of the delivery
    #               log until the admin sends it); the admin may override it
    #               (WarpEngine::Feeds::FeedSetting)
    # [schema]      the key of a WarpEngine::Configuration#feed_schema
    # [catalog_url] the address of a software's page here, with
    #               <tt>%{name}</tt>; default the site URL's <tt>/catalog/%{name}</tt>
    module Publishing
      # Marks the including class as publishing.
      def self.included(base)
        base.define_singleton_method(:publishing?) { true }
      end

      # Returns the configured publish mode: +auto+ or +manual+.
      def configured_publish_mode = (options[:publish] || :auto).to_s

      # Returns the publish mode in force: the admin's
      # (WarpEngine::Feeds::FeedSetting), else the configured one.
      def publish_mode = FeedSettingRepository.find_for(key)&.publish_mode.presence || configured_publish_mode

      # Returns +true+ when a publish waits for the admin.
      def manual? = publish_mode == "manual"

      # Returns the feed's WarpEngine::Feeds::MetadataSchema, or +nil+.
      def metadata_schema = MetadataSchema.find(options[:schema])

      # Returns the address of +software+'s page in this catalog, or +nil+
      # when neither the +catalog_url+ option nor the site URL is set.
      def catalog_url(software)
        template = options[:catalog_url].presence
        return format(template.to_s, name: software.name) if template

        site = WarpEngine.config.site_url.to_s.chomp("/")
        site.empty? ? nil : "#{site}/catalog/#{software.name}"
      end

      # Returns the newest kept stable WarpEngine::Catalog::Release of
      # +software+, the one a publish sends, or +nil+.
      def publishable_release(software)
        Catalog::ReleaseRepository.newest(channels: [ Catalog::ReleaseChannel::STABLE ], name: software.name, limit: 1).first
      end

      # Returns why +software+ and +release+ cannot go out for their
      # metadata (the schema's problems in one sentence), or +nil+.
      def metadata_refusal(software, release)
        problems = MetadataComposer.new(self).compose(software, release).problems
        problems.any? ? "the #{key} metadata is incomplete: #{problems.join('; ')}" : nil
      end

      private

      def check_publishing!
        mode = configured_publish_mode
        raise ConfigurationError, "#{key}: publish must be auto or manual, not #{mode}" unless FeedSetting::PUBLISH_MODES.include?(mode)
        return if options[:schema].nil? || metadata_schema

        raise ConfigurationError, "#{key}: unknown feed schema #{options[:schema]}"
      end
    end
  end
end
