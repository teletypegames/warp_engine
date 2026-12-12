module WarpEngine
  module Catalog
    # Counts for the catalog's filter values.
    class SoftwareFacetsController < ApiController
      include CatalogFilters

      resource_description do
        short "Catalog facets"
      end

      api :GET, "/api/software/facets", "How many softwares each filter value would show"
      desc <<~DESC
        Takes the same filters as `/api/software`. Every count is faceted: it says how many
        softwares the value would show given the *other* filters as they stand, which is
        the number a person asks about when looking at a filter chip. A null category is
        counted under the empty key.
      DESC
      param :owner_id, :number, required: false, desc: "Filter to the softwares of one owner"
      param :status, String, required: false, desc: "Comma-separated status keys"
      param :platform, String, required: false, desc: "One platform name"
      param :category, String, required: false, desc: "One category key"
      param :tag, Hash, required: false, desc: "Named tags: tag[origin]=adaptation; several values of one tag comma-separated (any of them), several tags all at once; none matches the softwares without a value (see /api/software/vocabulary)"
      param :q, String, required: false, desc: "Text matched against title and name"
      param :allow, String, required: false, desc: "Comma-separated tag:value entries a software must match (within one tag any of them, across tags all); with deny it replaces audience"
      param :deny, String, required: false, desc: "Comma-separated tag:value entries that keep a software out"
      param :audience, %w[clients public], required: false, desc: "Apply the rule the host set for this audience (clients: what a store lists by default); a store passes it without knowing the catalog's tags"
      returns code: 200, desc: "Counts per status, platform and category" do
        property :api, Integer, desc: "Shape version of this JSON"
        property :total, Integer, desc: "Softwares matching every filter"
        property :statuses, Hash, desc: "status key => count"
        property :platforms, Hash, desc: "platform => count"
        property :categories, Hash, desc: "category key => count"
        property :tags, Hash, desc: "tag key => { value key => count }; the softwares without a value under the empty key"
      end
      # <tt>GET /api/software/facets</tt>.
      #
      # Takes the filters of <tt>GET /api/software</tt> and renders
      # WarpEngine::Catalog::SoftwareService#facets: the total matching every filter and,
      # per status, platform and category, how many softwares that value would
      # show given the other filters.
      def show
        render json: SoftwareService.new.facets(subject: current_subject, **catalog_filters)
      end
    end
  end
end
