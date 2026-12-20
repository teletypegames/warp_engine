module WarpEngine
  module Feeds
    class ActivityPub
      # The outbox of an actor: its posts, newest first.
      class OutboxesController < BaseController
        api :GET, "/ap/actors/:id/outbox", "The posts of an actor"
        desc "Public: the posts of an actor, paged."
        param :id, :number, required: true, desc: "The number in the actor's address (/ap/actors/:id)"
        param :page, :number, required: false, desc: "Page from 1; without it the collection"
        returns code: 200, desc: "OrderedCollection, or with page an OrderedCollectionPage (application/activity+json)" do
          property :id, String, desc: "Its address"
          property :type, String, desc: "OrderedCollection or OrderedCollectionPage"
          property :totalItems, Integer, desc: "How many posts (the collection)"
          property :first, String, desc: "The first page, when there are posts (the collection)"
          property :partOf, String, desc: "The collection (a page)"
          property :orderedItems, Array, desc: "Create activities of a software's posts, or Announce of the catalog's boosts, newest first (a page)"
          property :next, String, desc: "The next page, when there is one (a page)"
        end
        error code: 404, desc: "ActivityPub is off, or no enabled actor at this address"
        # <tt>GET /ap/actors/:id/outbox(?page=N)</tt>: renders the
        # +OrderedCollection+, or with +page+ one +OrderedCollectionPage+ of
        # WarpEngine::Feeds::ActivityPub::PAGE_SIZE activities
        # (WarpEngine::Feeds::ActivityPub::CatalogService#outbox). 404 for an unknown actor.
        def show
          actor = served_actor
          return head(:not_found) if actor.nil?

          url = "#{actor.uri}/outbox"
          page = page_param
          return render_document(Documents.collection(url, service.outbox_size(actor))) if page.nil?

          items, more = service.outbox(actor, page: page)
          render_document(Documents.page(url, page, items, more: more))
        end
      end
    end
  end
end
