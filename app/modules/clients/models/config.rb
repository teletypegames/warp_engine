module WarpEngine
  module Clients
    # What a host sets for one of the store engines it serves (table
    # +client_configs+; WarpEngine::Clients): every field is optional, a
    # blank one takes the default WarpEngine::Clients::ConfigService works out.
    #
    # [client]         the store engine, a WarpEngine::Clients key; unique
    # [software_name]  the catalog software the engine is released as
    # [name]           the store's name on the machine
    # [store_key]      the store id: the folder and file names on the machine
    # [subfolder]      the folder the games go into
    # [allowed_tags]   <tt>tag:value</tt> entries a software must match to be
    #                  listed by the store (WarpEngine::Catalog::TagRule)
    # [denied_tags]    <tt>tag:value</tt> entries that keep a software out;
    #                  with both lists empty the +clients+ audience decides
    #                  (WarpEngine::Catalog::Audiences)
    # [logo_urls]      the store's logo: image URLs ending in .png or .svg
    # [pinned_version] the engine release every machine runs, instead of the
    #                  newest stable one: a rollback for all of them at once
    class Config < ApplicationRecord
      self.table_name = "client_configs"

      # The form a store id takes: lowercase letters, digits and dashes.
      STORE_KEY = /\A[a-z0-9][a-z0-9-]*\z/
      # The extensions a store logo may have.
      LOGO = %r{\Ahttps?://\S+\.(png|svg)\z}i

      validates :client, presence: true, uniqueness: true, inclusion: { in: ->(_) { Clients.keys } }
      validates :store_key, format: { with: STORE_KEY }, allow_blank: true
      validates :subfolder, format: { with: %r{\A[^/]+\z} }, allow_blank: true
      validate :tag_entries_known
      validate :logos_are_images

      # Sets the +allowed_tags+ from a list or a String of <tt>tag:value</tt>
      # entries separated by commas or white space; empty clears it.
      def allowed_tags=(value)
        super(tag_entries(value))
      end

      # Sets the +denied_tags+ like #allowed_tags=.
      def denied_tags=(value)
        super(tag_entries(value))
      end

      # Returns the store's own WarpEngine::Catalog::TagRule, or +nil+ when
      # both lists are empty (the +clients+ audience then decides).
      def rule
        return nil if allowed_tags.blank? && denied_tags.blank?

        Catalog::TagRule.build(allow: allowed_tags || [], deny: denied_tags || [])
      end

      # Sets the logo URLs from a list, or from a String with one URL per line.
      def logo_urls=(value)
        list = value.is_a?(String) ? value.split(/\s+/) : Array(value)
        super(list.map(&:to_s).compact_blank.presence)
      end

      private

      def tag_entries(value)
        list = value.is_a?(String) ? value.split(/[\s,]+/) : Array(value)
        list.map { |entry| entry.to_s.strip.downcase }.compact_blank.uniq.presence
      end

      def tag_entries_known
        { allowed_tags: :allow, denied_tags: :deny }.each do |attribute, side|
          unknown = Catalog::TagRule.build(side => Array(public_send(attribute))).unknown
          errors.add(attribute, "has unknown tags or values: #{unknown.join(', ')}") if unknown.any?
        rescue ArgumentError => e
          errors.add(attribute, e.message)
        end
      end

      def logos_are_images
        bad = Array(logo_urls).reject { |url| url.to_s.match?(LOGO) }
        errors.add(:logo_urls, "takes http(s) URLs of .png or .svg images: #{bad.join(', ')}") if bad.any?
      end
    end
  end
end
