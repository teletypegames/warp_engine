module WarpEngine
  module Catalog
    # Reads the links of the softwares (WarpEngine::Catalog::SoftwareLink).
    #
    #   SoftwareLinkRepository.find_kept(params[:id])
    class SoftwareLinkRepository < ApplicationRepository
      # Returns WarpEngine::Catalog::SoftwareLink.
      def self.model = SoftwareLink

      # Returns the kept link +id+. Raises ActiveRecord::RecordNotFound.
      def find_kept(id) = scope.kept.find(id)

      # Returns the link of +software_id+ labelled +label+ (kept or not), or a
      # new one (not saved).
      def find_or_initialize_label(software_id:, label:) = scope.find_or_initialize_by(software_id: software_id, label: label)

      # Returns the link of +software_id+ to a page of the store at +base_url+
      # (a kept one first, then a deleted one), or a new one (not saved).
      def find_or_initialize_store(software_id:, base_url:)
        links = scope.where(software_id: software_id).order(:id).select { |link| ExternalStores.under?(link.url, base_url) }
        links.find { |link| link.deleted_at.nil? } || links.first || scope.new(software_id: software_id)
      end

      # Returns the kept store links of kept softwares, their software and its
      # releases loaded, ordered by software name; only those to the store at
      # +base_url+ when given.
      def stores(base_url: nil)
        links = scope.kept.joins(:software).merge(Software.kept)
        ids = links.select { |link| base_url.blank? ? link.store? : link.store_base_url == base_url }.map(&:id)
        links.where(id: ids).includes(:carried_release, software: :releases).order("softwares.name", :id)
      end

      # Returns the kept link of +software_id+ to a page of the store at +base_url+, or +nil+.
      def find_kept_store(software_id:, base_url:)
        scope.kept.where(software_id: software_id).order(:id).find { |link| ExternalStores.under?(link.url, base_url) }
      end
    end
  end
end
