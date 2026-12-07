module WarpEngine
  module Feeds
    class ActivityPub
      # The followers of an actor: only how many, the list stays private.
      class FollowersController < BaseController
        api :GET, "/ap/actors/:id/followers", "How many follow an actor"
        desc "Public: the size of the followers collection; its members are not listed."
        param :id, :number, required: true, desc: "Actor id"
        # <tt>GET /ap/actors/:id/followers</tt>: renders an +OrderedCollection+
        # with +totalItems+ only. 404 for an unknown actor.
        def show
          return head(:not_found) if served_actor.nil?

          url = "#{ActivityPub.actor_url(served_actor.id)}/followers"
          render_document(Documents.collection(url, served_actor.followers.count).except(:first))
        end
      end
    end
  end
end
