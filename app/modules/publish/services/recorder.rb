module WarpEngine
  module Publish
    # Writes the catalog records of a publish in one transaction. Every write
    # restores a soft-deleted record instead of creating a second one.
    class Recorder
      # The label of the link the metadata's +site+ becomes.
      SITE_LABEL = "Source Code".freeze

      # [definition] the WarpEngine::Platform::Definition of the platform
      def initialize(definition)
        @definition = definition
      end

      # Creates or updates the WarpEngine::Catalog::Software named in +metadata+ (its
      # +site+ becomes a WarpEngine::Catalog::SoftwareLink, its +repo+ the
      # WarpEngine::Catalog::SoftwareSource; a
      # +forks_allowed+ given as text is read as a boolean), creates the
      # WarpEngine::Catalog::Release +version+ when new, writes a WarpEngine::Catalog::ReleaseAsset
      # for every <tt>kind => path</tt> of +assets+ (the software's +app+ is
      # the variant of the definition, +nil+ without variants), sets the release's
      # +notes+ from the metadata's +notes+ (cut to WarpEngine::Catalog::Release::NOTES_LENGTH;
      # a publish without notes keeps the ones it has), soft-deletes the assets
      # of kinds the platform no longer publishes, and binds the release to
      # its web runtime from the metadata's +web+ section (Publish::WebBinder).
      # The metadata's +tags+ set only the named tags they name; a tag or value
      # the host does not declare is left out with a warning in the log, and
      # so is the +status+ tag (the admin decides it). Its +category+ sets the
      # builtin +category+ tag the same way: a value the catalog does not
      # have (or a catalog without the tag) is left out with a warning. A
      # +product+ whose main variant is not in the catalog yet is kept, with a
      # warning in the log.
      #
      # Returns the WarpEngine::Catalog::Release. Raises ActiveRecord::RecordInvalid when a
      # record does not save.
      def record(metadata, version, assets)
        attributes = software_attributes(metadata)
        ActiveRecord::Base.transaction do
          software = restore(Catalog::SoftwareRepository.find_or_initialize_by_name(attributes[:name]), attributes.except(:name))
          warn_missing_product(software)
          restore(Catalog::SoftwareLinkRepository.find_or_initialize_label(software_id: software.id, label: SITE_LABEL), url: metadata[:site]) if metadata[:site].present?
          record_source(software, metadata[:repo]) if metadata[:repo].present?
          record_storefronts(software, metadata[:storefronts]) if metadata[:storefronts].present?
          Feeds::SoftwareMetadataService.new.record_publish(software: software, feeds: metadata[:feeds]) if metadata[:feeds].present?

          release = restore(Catalog::ReleaseRepository.find_or_initialize_version(software_id: software.id, version: version), release_attributes(metadata))
          assets.each do |kind, path|
            restore(Catalog::ReleaseAssetRepository.find_or_initialize_kind(release_id: release.id, kind: kind), path: path)
          end
          Catalog::ReleaseAssetRepository.kept_of_release_except(release.id, @definition.expected_kinds).find_each(&:soft_delete!)
          WebBinder.new(Platform.find(@definition.name, app: @definition.app)).bind(release, metadata[:web])
          release
        end
      end

      private

      def software_attributes(metadata)
        attributes = metadata.except(:site, :repo, :web, :notes, :storefronts, :feeds).merge(platform: @definition.name, app: @definition.app)
        attributes[:tags] = declared_tags(attributes[:name], attributes[:tags]) if attributes.key?(:tags)
        attributes.delete(:category) unless category_declared?(attributes[:name], attributes[:category])
        if attributes.key?(:forks_allowed)
          attributes[:forks_allowed] = ActiveModel::Type::Boolean.new.cast(attributes[:forks_allowed]) != false
        end
        attributes
      end

      def declared_tags(name, tags)
        unknown = Catalog::Tags.unknown(tags)
        Rails.logger.warn("[WarpEngine::Publish] #{name}: tags not declared here, left out: #{unknown.join(', ')}") if unknown.any?
        known = Catalog::Tags.known(tags)
        Rails.logger.warn("[WarpEngine::Publish] #{name}: the status is set in the admin, not by a publish") if known.key?(Catalog::Tags::STATUS)
        known.except(Catalog::Tags::STATUS)
      end

      def category_declared?(name, category)
        return true if category.to_s.strip.empty? && Catalog::Tags.find(Catalog::Tags::CATEGORY)
        return true if Catalog::Tags.valid?(Catalog::Tags::CATEGORY, category.to_s.strip)

        Rails.logger.warn("[WarpEngine::Publish] #{name}: category #{category} is not a category here, left out")
        false
      end

      def warn_missing_product(software)
        key = software.product
        return if key.nil? || Catalog::SoftwareRepository.find_kept_by_name(key)

        Rails.logger.warn("[WarpEngine::Publish] #{software.name}: product #{key} is not in the catalog yet; the variants link once it is")
      end

      def release_attributes(metadata)
        notes = metadata[:notes].to_s.strip
        notes.empty? ? {} : { notes: notes.truncate(Catalog::Release::NOTES_LENGTH) }
      end

      def record_source(software, url)
        restore(Catalog::SoftwareSourceRepository.for_software(software), url: url)
      end

      def record_storefronts(software, storefronts)
        storefronts.to_h.each do |key, url|
          storefront = Catalog::Storefronts.find(key)
          if storefront.nil?
            Rails.logger.warn("[WarpEngine::Publish] #{software.name}: unknown storefront #{key}, left out")
            next
          end
          next if url.blank?

          link = Catalog::SoftwareLinkRepository.find_or_initialize_storefront(software_id: software.id, storefront: storefront.key)
          restore(link, url: url.to_s, label: link.label.presence || storefront.label)
        end
      end

      def restore(record, attributes)
        record.assign_attributes(attributes.merge(deleted_at: nil))
        record.save!
        record
      end
    end
  end
end
