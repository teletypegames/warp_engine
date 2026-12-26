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

      # Returns the link of +software_id+ to the store at +base_url+ (kept or
      # not), or a new one (not saved).
      def find_or_initialize_store(software_id:, base_url:)
        scope.find_or_initialize_by(software_id: software_id, store: true, base_url: SoftwareLink.normalize_base_url(base_url))
      end

      # Returns the kept store links of kept softwares, their software and its
      # releases loaded, ordered by software name then store; only those to the
      # store at +base_url+ when given.
      def stores(base_url: nil)
        links = scope.kept.where(store: true)
                     .joins(:software).merge(Software.kept)
                     .includes(:carried_release, software: :releases)
                     .order("softwares.name", :base_url)
        base_url.blank? ? links : links.where(base_url: SoftwareLink.normalize_base_url(base_url))
      end

      # Returns the base URLs of the stores the kept softwares have a kept
      # link to, each once, in order.
      def store_base_urls = stores.except(:includes, :order).distinct.pluck(:base_url).sort

      # Returns the kept link of +software_id+ to the store at +base_url+, or +nil+.
      def find_kept_store(software_id:, base_url:)
        scope.kept.find_by(software_id: software_id, store: true, base_url: SoftwareLink.normalize_base_url(base_url))
      end
    end
  end
end
