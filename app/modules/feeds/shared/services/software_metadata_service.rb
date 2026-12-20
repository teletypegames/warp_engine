module WarpEngine
  module Feeds
    # Reads and writes the feeds' own metadata of the softwares
    # (WarpEngine::Feeds::SoftwareMetadata), checked against each feed's
    # schema (WarpEngine::Feeds::MetadataSchema).
    class SoftwareMetadataService
      # Raised for a feed without a metadata schema (Base#metadata_schema).
      class NoSchema < Error; end

      # Returns what the feed +feed+ would send for +software+: a
      # WarpEngine::Feeds::MetadataComposer::Result for its newest stable
      # release (or none).
      def preview(feed:, software:)
        MetadataComposer.new(feed).compose(software, feed.metadata_release(software))
      end

      # Replaces the own metadata of +software+ on +feed+ with +data+ (read
      # with MetadataSchema#coerce; keys the schema lacks are dropped). Returns
      # the saved WarpEngine::Feeds::SoftwareMetadata. Raises NoSchema when
      # +feed+ is +nil+ or has no metadata schema.
      def save(feed:, software:, data:)
        schema = schema_of(feed)
        owner = feed #: Base
        record = SoftwareMetadataRepository.find_or_initialize_for(owner.key, software.id)
        record.update!(data: schema.coerce(data))
        record
      end

      # Merges the +feeds+ object of a publish's metadata (feed key to an
      # object) into the own metadata of +software+, feed by feed. A feed key
      # without a feed with a schema, and a field its schema does
      # not have, is left out with a warning in the log. Returns the keys of
      # the feeds it wrote.
      def record_publish(software:, feeds:)
        feeds.to_h.filter_map do |key, values|
          feed = Feeds[key]
          next warn_unknown(software, "feed #{key}") unless feed&.metadata_schema

          merge(feed, software, values.to_h.stringify_keys)
          feed.key
        end
      end

      private

      def schema_of(feed)
        raise NoSchema, "no feed with a metadata schema" if feed.nil?

        schema = feed.metadata_schema
        raise NoSchema, "the #{feed.key} feed has no metadata schema" if schema.nil?

        schema
      end

      def merge(feed, software, values)
        schema = feed.metadata_schema #: MetadataSchema
        unknown = values.keys - schema.fields.map(&:name)
        warn_unknown(software, "#{feed.key} field(s) #{unknown.join(', ')}") if unknown.any?
        record = SoftwareMetadataRepository.find_or_initialize_for(feed.key, software.id)
        record.update!(data: record.values.deep_merge(schema.coerce(values.slice(*schema.fields.map(&:name)))))
      end

      def warn_unknown(software, what)
        Rails.logger.warn("[WarpEngine::Feeds] #{software.name}: unknown #{what} in the metadata's feeds, left out")
        nil
      end
    end
  end
end
