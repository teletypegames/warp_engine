module WarpEngine
  module Feeds
    class ActivityPub
      # The JSON-LD context of the engine's <tt>we:</tt> terms.
      class ContextsController < BaseController
        api :GET, "/ap/context.jsonld", "The JSON-LD context of the we: terms"
        desc "Public: documents the terms the posts of this engine carry."
        # <tt>GET /ap/context.jsonld</tt>: renders
        # WarpEngine::Feeds::ActivityPub::Documents.context as <tt>application/ld+json</tt>.
        def show
          render json: Documents.context, content_type: "application/ld+json"
        end
      end
    end
  end
end
