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

      # Returns the store link of +software_id+ to the storefront +storefront+
      # (kept or not), or a new one (not saved).
      def find_or_initialize_storefront(software_id:, storefront:)
        scope.find_or_initialize_by(software_id: software_id, kind: "store", storefront: storefront.to_s)
      end

      # Returns the kept store links that follow their updates
      # (+track_updates+) of kept softwares, their software and its releases
      # loaded, ordered by software name then storefront; only those to
      # +storefront+ when given.
      def tracked(storefront: nil)
        links = scope.kept.where(kind: "store", track_updates: true)
                     .joins(:software).merge(Software.kept)
                     .includes(:carried_release, software: :releases)
                     .order("softwares.name", :storefront)
        key = storefront.to_s
        key.empty? ? links : links.where(storefront: key)
      end

      # Returns the kept store link of +software_id+ to +storefront+, or +nil+.
      def find_kept_storefront(software_id:, storefront:)
        scope.kept.find_by(software_id: software_id, kind: "store", storefront: storefront.to_s)
      end
    end
  end
end
