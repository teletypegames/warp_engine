module WarpEngine
  module Feeds
    class ActivityPub
      # The followers of an actor: only how many, the list stays private.
      class FollowersController < BaseController
        api :GET, "/ap/actors/:id/followers", "How many follow an actor"
        desc "Public: the size of the followers collection; its members are not listed."
        param :id, :number, required: true, desc: "The number in the actor's address (/ap/actors/:id)"
        returns code: 200, desc: "OrderedCollection (application/activity+json)" do
          property :id, String, desc: "Its address"
          property :type, String, desc: "OrderedCollection"
          property :totalItems, Integer, desc: "How many follow the actor"
        end
        error code: 404, desc: "ActivityPub is off, or no enabled actor at this address"
        # <tt>GET /ap/actors/:id/followers</tt>: renders an +OrderedCollection+
        # with +totalItems+ only. 404 for an unknown actor.
        def show
          actor = served_actor
          return head(:not_found) if actor.nil?

          url = "#{actor.uri}/followers"
          render_document(Documents.collection(url, actor.followers.count).except(:first))
        end
      end
    end
  end
end
