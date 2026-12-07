module WarpEngine
  module Feeds
    class ActivityPub
      # The pinned posts of an actor: its newest one, so a new follower sees
      # it on the profile.
      class FeaturedController < BaseController
        api :GET, "/ap/actors/:id/featured", "The pinned posts of an actor"
        desc "Public: Mastodon reads this collection when it first sees an actor."
        param :id, :number, required: true, desc: "Actor id"
        # <tt>GET /ap/actors/:id/featured</tt>: renders the +OrderedCollection+
        # of WarpEngine::Feeds::ActivityPub::CatalogService#featured. 404 for an unknown actor.
        def show
          return head(:not_found) if served_actor.nil?

          url = "#{ActivityPub.actor_url(served_actor.id)}/featured"
          render_document(Documents.featured(url, service.featured(served_actor)))
        end
      end
    end
  end
end
