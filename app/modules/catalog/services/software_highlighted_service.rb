module WarpEngine
  module Catalog
    # Finds the highlighted software of the catalog.
    class SoftwareHighlightedService
      include WarpEngine::Catalog::SoftwareResponseBuilder

      # Returns the catalog response of the newest highlighted software that the
      # access policy shows +subject+ (+nil+ for anonymous), built like a
      # WarpEngine::Catalog::SoftwareDetailSerializer entry of the catalog, or +nil+ when
      # there is none.
      def show(subject: nil)
        software = visible_scope(subject)
          .includes(releases: :release_assets)
          .includes(:links, :source, :software_images)
          .where(highlighted: true)
          .order(id: :desc)
          .first
        return nil unless software

        releases = software.releases.to_a
        build_response(software, releases, download_counts_for(releases.map(&:id)), subject: subject)
      end
    end
  end
end
