module WarpEngine
  module Feeds
    class ActivityPub
      # NodeInfo: what kind of server this is, for the fediverse's directories
      # and for servers that show where an account lives.
      class NodeinfosController < BaseController
        api :GET, "/.well-known/nodeinfo", "Where the NodeInfo document is"
        desc "Public: the link to the NodeInfo 2.1 document."
        returns code: 200, desc: "JSON" do
          property :links, Array, desc: "rel: the NodeInfo 2.1 schema, href: /ap/nodeinfo/2.1"
        end
        error code: 404, desc: "ActivityPub is off"
        # <tt>GET /.well-known/nodeinfo</tt>: renders
        # WarpEngine::Feeds::ActivityPub::Documents.nodeinfo_links.
        def index
          render json: Documents.nodeinfo_links
        end

        api :GET, "/ap/nodeinfo/2.1", "The NodeInfo 2.1 document"
        desc "Public: the software, its version, the protocol and how many actors and posts there are."
        returns code: 200, desc: "NodeInfo 2.1 (application/json with the 2.1 profile)" do
          property :version, String, desc: "2.1"
          property :software, Hash, desc: "name (warp-engine), version, homepage"
          property :protocols, Array, desc: "activitypub"
          property :openRegistrations, :boolean, desc: "Always false"
          property :usage, Hash, desc: "users.total, activeMonth, activeHalfyear: the enabled actors; localPosts: the kept posts"
          property :metadata, Hash, desc: "nodeName: the catalog's name"
        end
        error code: 404, desc: "ActivityPub is off"
        # <tt>GET /ap/nodeinfo/2.1</tt>: renders
        # WarpEngine::Feeds::ActivityPub::Documents.nodeinfo with the counts of
        # WarpEngine::Feeds::ActivityPub::CatalogService#node_stats.
        def show
          render json: Documents.nodeinfo(**service.node_stats),
                 content_type: "application/json; profile=\"#{Documents::NODEINFO_SCHEMA}#\""
        end
      end
    end
  end
end
