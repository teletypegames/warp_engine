module WarpEngine
  module Catalog
    # The software catalog.
    class SoftwareController < ApiController
      include CatalogFilters

      resource_description do
        short "Software catalog"
      end

      def_param_group :software_link do
        property :ID, Integer, desc: "Link ID"
        property :softwareId, Integer, desc: "Parent software ID"
        property :label, String, desc: "Link label (e.g. GitHub)"
        property :url, String, desc: "Link URL"
        property :store, [ true, false ], desc: "Whether it is the software's page in a store somewhere else"
        property :baseUrl, String, desc: "The store's home (null for a plain link)"
      end

      def_param_group :software_image do
        property :url, String, desc: "Image URL (e.g. /api/image/123)"
        property :isDefault, :boolean, desc: "Default image flag"
        property :position, Integer, desc: "Display order"
      end

      def_param_group :release do
        property :ID, Integer, desc: "Release ID"
        property :softwareId, Integer, desc: "Parent software ID"
        property :version, String, desc: "Version string"
        property :packagePath, String, desc: "Package file path"
        property :cartridgePath, String, desc: "The package file path under its API 5 name"
        property :sourcePath, String, desc: "Source file path"
        property :htmlFolderPath, String, desc: "HTML playable folder path"
        property :docsFolderPath, String, desc: "Documentation folder path"
        property :downloadCount, Integer, desc: "Download count for this release"
      end

      api :GET, "/api/software", "The catalog: every visible software with its releases, whole or one page at a time"
      desc <<~DESC
        Without `page` the whole catalog comes back in one envelope, which is what every
        reader before API version 2 expects to find under `softwares`. With `page` the
        same envelope carries one page of `per_page` entries (default and ceiling are the
        host's `catalog_page_size` and `catalog_max_page_size`), and `nextPage` says
        whether there is another. Filters narrow the catalog before it is paged; the
        access policy decides visibility before either.
      DESC
      param :owner_id, :number, required: false, desc: "Filter to the softwares of one owner (publisher)"
      param :page, :number, required: false, desc: "Page number, from 1; absent means the whole catalog"
      param :per_page, :number, required: false, desc: "Entries per page, capped by the host"
      param :status, String, required: false, desc: "Comma-separated status keys (see /api/software/vocabulary)"
      param :platform, String, required: false, desc: "One platform name"
      param :category, String, required: false, desc: "One category key"
      param :tag, Hash, required: false, desc: "Named tags: tag[origin]=adaptation; several values of one tag comma-separated (any of them), several tags all at once; none matches the softwares without a value (see /api/software/vocabulary)"
      param :q, String, required: false, desc: "Text matched against title and name"
      param :product, String, required: false, desc: "Only the variants of one product: the main variant's name"
      param :allow, String, required: false, desc: "Comma-separated tag:value entries a software must match (within one tag any of them, across tags all); with deny it replaces audience"
      param :deny, String, required: false, desc: "Comma-separated tag:value entries that keep a software out"
      param :audience, %w[clients public], required: false, desc: "Apply the rule the host set for this audience (clients: what a store lists by default); a store passes it without knowing the catalog's tags"
      param :sort, %w[title updated newest], required: false, desc: "Order; title by default"
      returns code: 200, desc: "Envelope with the page and the softwares array" do
        property :api, Integer, desc: "Shape version of this JSON (WarpEngine::API_VERSION)"
        property :page, Integer, desc: "This page, from 1"
        property :perPage, Integer, desc: "Entries per page"
        property :total, Integer, desc: "Softwares matching the filters, all pages"
        property :totalPages, Integer, desc: "Pages at this size"
        property :nextPage, Integer, desc: "The next page, or null on the last"
        property :softwares, Array, desc: "Array of software entries" do
          property :ID, Integer, desc: "Software ID"
          property :name, String, desc: "Internal name"
          property :title, String, desc: "Display title"
          property :author, String, desc: "Author name"
          property :desc, String, desc: "Short description"
          property :story, String, desc: "Long description / story"
          property :license, String, desc: "License type"
          property :platform, String, desc: "Platform (one of WarpEngine::Platform.names)"
          property :status, String, desc: "Status (development, demo, released, archived)"
          property :highlighted, :boolean, desc: "Currently highlighted"
          property :tags, Hash, desc: "Named tags it carries: tag key => value key (see /api/software/vocabulary)"
          property :product, Hash, desc: "The variants of the same program on other platforms the caller may see (key, title, softwares: name, title, platform, latestVersion), or null with fewer than two"
          property :disabledKinds, Array, of: String, desc: "The asset kinds the software turns off; web: no web play, stores: the store engines skip it"
          property :imageUrl, String, desc: "Default image URL"
          property :links, Array, desc: "Links to pages of the software (its git repository is source)" do
            property :ID, Integer, desc: "Link ID"
            property :label, String, desc: "Link label"
            property :url, String, desc: "Link URL"
          end
          property :images, Array, desc: "Image gallery" do
            property :url, String, desc: "Image URL"
            property :isDefault, :boolean, desc: "Default image flag"
            property :position, Integer, desc: "Display order"
          end
        end
      end
      # <tt>GET /api/software</tt>.
      #
      # Renders the catalog envelope from WarpEngine::Catalog::SoftwareService#index: the
      # softwares visible to the caller with their releases, filtered by
      # +owner_id+, +status+ (comma-separated keys), +platform+, +category+,
      # +tag+ (named tags) and +q+, ordered by +sort+; <tt>channel=beta</tt> lets a newer pre-release be
      # the latest release. Without +page+ the whole catalog comes back; with
      # +page+ (and optional +per_page+) one page of it, with paging fields.
      def index
        render json: SoftwareService.new.index(
          subject: current_subject, page: params[:page], per_page: params[:per_page], sort: params[:sort],
          channel: params[:channel] == ReleaseChannel::BETA ? ReleaseChannel::BETA : ReleaseChannel::STABLE,
          **catalog_filters
        )
      end
    end
  end
end
