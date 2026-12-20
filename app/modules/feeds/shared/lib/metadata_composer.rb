module WarpEngine
  module Feeds
    # Puts together the metadata a feed sends or serves for one software:
    # the schema's defaults (WarpEngine::Feeds::MetadataSchema), over them the
    # mapped values, over those the feed's own values
    # (WarpEngine::Feeds::SoftwareMetadata), objects merged key by key; then
    # checks the result against the schema.
    #
    #   result = MetadataComposer.new(feed).compose(software, release)
    #   result.problems # => ["genre is missing"]
    class MetadataComposer
      # What #compose answers: the outgoing +data+, the +mapped+ and +own+
      # values it came from, and the schema's +problems+ with it.
      class Result < ::Data.define(:data, :mapped, :own, :problems)
        # Returns +true+ when the schema has nothing against the data.
        def complete? = problems.empty?
      end

      # What a mapping block without a source gets: the +software+, the
      # +release+ (or +nil+) and the +feed+.
      class Context < ::Data.define(:software, :release, :feed)
        # Returns the value key of the software's tag +key+ (builtin ones too), or +nil+.
        def tag(key) = software.tags(builtin: true)[key.to_s]

        # Returns the address of the software's page in this catalog: the
        # feed's (Publishing#catalog_url), else the site URL's
        # <tt>/catalog/NAME</tt>, or +nil+ without a site URL.
        def catalog_url
          if feed.respond_to?(:catalog_url)
            publishing = feed #: Base & Publishing
            return publishing.catalog_url(software)
          end

          site = WarpEngine.config.site_url.to_s.chomp("/")
          site.empty? ? nil : "#{site}/catalog/#{software.name}"
        end

        # Returns the software's platform name.
        def platform = software.platform

        # Returns the release notes, or +nil+.
        def notes = release&.notes
      end

      # The feed (WarpEngine::Feeds::Base#metadata_schema) whose schema holds.
      attr_reader :feed

      # [feed] the feed
      def initialize(feed)
        @feed = feed
      end

      # Returns the Result for +software+ and +release+ (or +nil+). Without a
      # schema the data is empty and complete.
      def compose(software, release = nil)
        schema = feed.metadata_schema
        return Result.new(data: {}, mapped: {}, own: {}, problems: []) if schema.nil?

        mapped = mapped_values(schema, Context.new(software: software, release: release, feed: feed))
        own = schema.coerce(SoftwareMetadataRepository.find_for(feed.key, software.id)&.values || {})
        data = schema.defaults.deep_merge(mapped).deep_merge(own)
        Result.new(data: data, mapped: mapped, own: own, problems: schema.problems(data))
      end

      private

      def mapped_values(schema, context)
        values = {} #: MetadataSchema::data
        schema.mappings.each_with_object(values) do |mapping, result|
          value = mapped_value(mapping, context)
          result[mapping.name] = value unless value.nil?
        end
      end

      def mapped_value(mapping, context)
        block = mapping.block
        source = mapping.source
        if source.nil?
          callable = block #: MetadataSchema::mapping_block
          return callable.call(context)
        end

        value = source_value(source, context)
        block ? block.call(value) : value
      end

      def source_value(source, context)
        text = source.to_s
        return context.tag(text.delete_prefix("tag:")) if text.start_with?("tag:")
        return context.catalog_url if text == "catalog_url"
        return context.notes if text == "notes"

        context.software.respond_to?(text) ? context.software.public_send(text) : nil
      end
    end
  end
end
