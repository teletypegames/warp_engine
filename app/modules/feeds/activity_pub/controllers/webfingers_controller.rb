module WarpEngine
  module Feeds
    class ActivityPub
      # WebFinger: how a fediverse server finds the actor of
      # <tt>@name@domain</tt>.
      class WebfingersController < BaseController
        api :GET, "/.well-known/webfinger", "The actor of a handle (WebFinger)"
        desc "Public: fediverse servers look up @name@domain here before they follow."
        param :resource, String, required: true, desc: "acct:name@domain"
        # <tt>GET /.well-known/webfinger?resource=acct:name@domain</tt>: renders
        # the JRD of the actor (WarpEngine::Feeds::ActivityPub::Documents.webfinger) as
        # <tt>application/jrd+json</tt>; 404 for an unknown handle or another domain.
        def show
          actor = service.actor_for_resource(params[:resource])
          return head(:not_found) if actor.nil?

          response.headers["Access-Control-Allow-Origin"] = "*"
          render json: Documents.webfinger(actor), content_type: "application/jrd+json"
        end
      end
    end
  end
end
