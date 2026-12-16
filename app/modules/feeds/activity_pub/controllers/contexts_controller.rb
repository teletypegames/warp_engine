module WarpEngine
  module Feeds
    class ActivityPub
      # The JSON-LD context of the engine's <tt>we:</tt> terms.
      class ContextsController < BaseController
        api :GET, "/ap/context.jsonld", "The JSON-LD context of the we: terms"
        desc "Public: documents the terms the posts of this engine carry."
        returns code: 200, desc: "application/ld+json" do
          property :"@context", Hash, desc: "we: the engine's namespace, and each term it defines"
        end
        error code: 404, desc: "ActivityPub is off"
        # <tt>GET /ap/context.jsonld</tt>: renders
        # WarpEngine::Feeds::ActivityPub::Documents.context as <tt>application/ld+json</tt>.
        def show
          render json: Documents.context, content_type: "application/ld+json"
        end
      end
    end
  end
end
