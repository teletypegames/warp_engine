module WarpEngine
  module Feeds
    # Reads and writes the feeds' own metadata of the softwares
    # (WarpEngine::Feeds::SoftwareMetadata), checked against each feed's
    # schema (WarpEngine::Feeds::MetadataSchema).
    class SoftwareMetadataService
      # Raised for a feed that is not a publishing feed with a schema.
      class NoSchema < Error; end

      # Returns what the feed +feed+ would send for +software+: a
      # WarpEngine::Feeds::MetadataComposer::Result for its newest stable
      # release (or none).
      def preview(feed:, software:)
        MetadataComposer.new(feed).compose(software, feed.publishable_release(software))
      end

      # Replaces the own metadata of +software+ on +feed+ with +data+ (read
      # with MetadataSchema#coerce; keys the schema lacks are dropped). Returns
      # the saved WarpEngine::Feeds::SoftwareMetadata. Raises NoSchema.
      def save(feed:, software:, data:)
        schema = schema_of(feed)
        record = SoftwareMetadataRepository.find_or_initialize_for(feed.key, software.id)
        record.update!(data: schema.coerce(data))
        record
      end

      # Merges the +feeds+ object of a publish's metadata (feed key to an
      # object) into the own metadata of +software+, feed by feed. A feed key
      # without a publishing feed with a schema, and a field its schema does
      # not have, is left out with a warning in the log. Returns the keys of
      # the feeds it wrote.
      def record_publish(software:, feeds:)
        feeds.to_h.filter_map do |key, values|
          feed = Feeds[key]
          next warn_unknown(software, "feed #{key}") unless feed.respond_to?(:metadata_schema) && feed.metadata_schema

          merge(feed, software, values.to_h.stringify_keys)
          feed.key
        end
      end

      private

      def schema_of(feed)
        schema = feed.respond_to?(:metadata_schema) ? feed.metadata_schema : nil
        raise NoSchema, "the #{feed.key} feed has no metadata schema" if schema.nil?

        schema
      end

      def merge(feed, software, values)
        schema = feed.metadata_schema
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
