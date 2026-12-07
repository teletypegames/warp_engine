module WarpEngine
  module Feeds
    class ActivityPub
      # The actors: a software's, or the catalog's own.
      class ActorsController < BaseController
        api :GET, "/ap/actors/:id", "An actor"
        desc "Public: fediverse servers read the profile and the key of an actor."
        param :id, :number, required: true, desc: "Actor id"
        # <tt>GET /ap/actors/:id</tt>: renders the actor
        # (WarpEngine::Feeds::ActivityPub::Documents.actor); a browser asking for HTML
        # is redirected to the public page. 404 for an unknown, disabled or no
        # longer visible actor.
        def show
          return head(:not_found) if served_actor.nil?

          page = Documents.page_of(served_actor)
          return redirect_to(page, allow_other_host: true) if wants_html? && page.present?

          render_document(Documents.actor(served_actor))
        end
      end
    end
  end
end
