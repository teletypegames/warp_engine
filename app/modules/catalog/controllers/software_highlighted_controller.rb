module WarpEngine
  module Catalog
    # The highlighted (featured) software.
    class SoftwareHighlightedController < ApiController
      resource_description do
        short "Highlighted software"
      end

      api :GET, "/api/software/highlighted", "Get currently highlighted software entry"
      returns code: 200, desc: "Highlighted software with releases and stats" do
        property :software, Hash, desc: "Software entry" do
          property :ID, Integer, desc: "Software ID"
          property :name, String, desc: "Internal name"
          property :title, String, desc: "Display title"
          property :author, String, desc: "Author name"
          property :desc, String, desc: "Short description"
          property :story, String, desc: "Long description / story"
          property :license, String, desc: "License type"
          property :platform, String, desc: "Platform (one of WarpEngine::Platform.names)"
          property :status, String, desc: "Status (development, demo, released, archived)"
          property :highlighted, :boolean, desc: "Highlighted flag"
          property :disabledKinds, Array, of: String, desc: "The asset kinds the software turns off; web: no web play, stores: the store engines skip it"
          property :imageUrl, String, desc: "Default image URL"
        end
        property :releases, Array, desc: "All releases" do
          property :ID, Integer, desc: "Release ID"
          property :version, String, desc: "Version string"
          property :packagePath, String, desc: "Package path"
          property :cartridgePath, String, desc: "The package path under its API 5 name"
          property :sourcePath, String, desc: "Source path"
          property :htmlFolderPath, String, desc: "HTML folder path"
          property :docsFolderPath, String, desc: "Docs folder path"
          property :downloadCount, Integer, desc: "Download count"
        end
        property :latestRelease, Hash, desc: "Latest release object"
        property :webPlayableRelease, Hash, desc: "Web-playable release (if any)"
        property :totalDownloads, Integer, desc: "Total download count across all releases"
      end
      error code: 404, desc: "No highlighted software found"
      # <tt>GET /api/software/highlighted</tt>.
      #
      # Renders the highlighted software visible to the caller, with its releases,
      # latest and web-playable release and total downloads (see
      # WarpEngine::Catalog::SoftwareDetailSerializer). Responds 404 when there is none.
      def show
        result = WarpEngine::Catalog::SoftwareHighlightedService.new.show(subject: current_subject)
        if result
          render json: result
        else
          render json: { error: "no highlighted software found" }, status: :not_found
        end
      end
    end
  end
end
