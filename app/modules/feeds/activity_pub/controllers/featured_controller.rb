module WarpEngine
  module Feeds
    class ActivityPub
      # The pinned posts of an actor: its newest one, so a new follower sees
      # it on the profile.
      class FeaturedController < BaseController
        api :GET, "/ap/actors/:id/featured", "The pinned posts of an actor"
        desc "Public: Mastodon reads this collection when it first sees an actor."
        param :id, :number, required: true, desc: "The number in the actor's address (/ap/actors/:id)"
        returns code: 200, desc: "OrderedCollection (application/activity+json)" do
          property :id, String, desc: "Its address"
          property :type, String, desc: "OrderedCollection"
          property :totalItems, Integer, desc: "How many posts are pinned (0 or 1)"
          property :orderedItems, Array, desc: "The newest post as a Note"
        end
        error code: 404, desc: "ActivityPub is off, or no enabled actor at this address"
        # <tt>GET /ap/actors/:id/featured</tt>: renders the +OrderedCollection+
        # of WarpEngine::Feeds::ActivityPub::CatalogService#featured. 404 for an unknown actor.
        def show
          actor = served_actor
          return head(:not_found) if actor.nil?

          url = "#{actor.uri}/featured"
          render_document(Documents.featured(url, service.featured(actor)))
        end
      end
    end
  end
end
