module WarpEngine
  module Feeds
    class ActivityPub
      # WebFinger: how a fediverse server finds the actor of
      # <tt>@name@domain</tt>.
      class WebfingersController < BaseController
        api :GET, "/.well-known/webfinger", "The actor of a handle (WebFinger)"
        desc "Public: fediverse servers look up @name@domain here before they follow. A host that mounts the " \
             "WebFinger of hailing_frequencies first answers there, and hands the engine's handles here through its webfinger_fallback."
        param :resource, String, required: true, desc: "acct:name@domain, or an actor's address"
        returns code: 200, desc: "JRD (application/jrd+json)" do
          property :subject, String, desc: "acct:name@domain"
          property :aliases, Array, desc: "The actor's address and its public page"
          property :links, Array, desc: "self: the actor (application/activity+json), profile-page: the public page"
        end
        error code: 404, desc: "ActivityPub is off, another domain or an unknown handle"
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
