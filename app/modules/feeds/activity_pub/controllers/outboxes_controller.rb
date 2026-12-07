module WarpEngine
  module Feeds
    class ActivityPub
      # The outbox of an actor: its posts, newest first.
      class OutboxesController < BaseController
        api :GET, "/ap/actors/:id/outbox", "The posts of an actor"
        desc "Public: the posts of an actor, paged."
        param :id, :number, required: true, desc: "Actor id"
        param :page, :number, required: false, desc: "Page from 1; without it the collection"
        # <tt>GET /ap/actors/:id/outbox(?page=N)</tt>: renders the
        # +OrderedCollection+, or with +page+ one +OrderedCollectionPage+ of
        # WarpEngine::Feeds::ActivityPub::PAGE_SIZE activities
        # (WarpEngine::Feeds::ActivityPub::CatalogService#outbox). 404 for an unknown actor.
        def show
          return head(:not_found) if served_actor.nil?

          url = "#{ActivityPub.actor_url(served_actor.id)}/outbox"
          return render_document(Documents.collection(url, service.outbox_size(served_actor))) if page_param.nil?

          items, more = service.outbox(served_actor, page: page_param)
          render_document(Documents.page(url, page_param, items, more: more))
        end
      end
    end
  end
end
