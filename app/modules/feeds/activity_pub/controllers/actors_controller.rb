module WarpEngine
  module Feeds
    class ActivityPub
      # The actors: a software's, or the catalog's own.
      class ActorsController < BaseController
        api :GET, "/ap/actors/:id", "An actor"
        desc "Public: fediverse servers read the profile and the key of an actor."
        param :id, :number, required: true, desc: "The number in the actor's address (/ap/actors/:id)"
        returns code: 200, desc: "The actor (application/activity+json)" do
          property :id, String, desc: "Its address"
          property :type, String, desc: "Service for a software, Application for the catalog"
          property :preferredUsername, String, desc: "The handle"
          property :name, String, desc: "The software's title or the catalog's name"
          property :summary, String, desc: "The software's description as HTML"
          property :url, String, desc: "Its public page"
          property :inbox, String, desc: "Its inbox"
          property :outbox, String, desc: "Its posts"
          property :followers, String, desc: "Its followers collection"
          property :featured, String, desc: "Its pinned posts"
          property :endpoints, Hash, desc: "sharedInbox: the shared inbox"
          property :icon, Hash, desc: "The cover image, when there is one"
          property :published, String, desc: "When it was made (ISO 8601)"
          property :publicKey, Hash, desc: "id (<address>#main-key), owner, publicKeyPem: the key its signatures are checked with"
        end
        returns code: 302, desc: "A browser asking for HTML goes to the public page"
        error code: 404, desc: "ActivityPub is off, or no enabled actor at this address"
        # <tt>GET /ap/actors/:id</tt>: renders the actor
        # (WarpEngine::Feeds::ActivityPub::Documents.actor); a browser asking for HTML
        # is redirected to the public page. 404 for an unknown, disabled or no
        # longer visible actor.
        def show
          actor = served_actor
          return head(:not_found) if actor.nil?

          page = Documents.page_of(actor)
          return redirect_to(page, allow_other_host: true) if wants_html? && page.present?

          render_document(Documents.actor(actor))
        end
      end
    end
  end
end
