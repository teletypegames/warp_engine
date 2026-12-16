module WarpEngine
  module Feeds
    class ActivityPub
      # The posts.
      class NotesController < BaseController
        api :GET, "/ap/notes/:id", "A post"
        desc "Public: fediverse servers read a post by its address."
        param :id, :number, required: true, desc: "The number in the post's address (/ap/notes/:id)"
        returns code: 200, desc: "The Note (application/activity+json)" do
          property :id, String, desc: "Its address"
          property :type, String, desc: "Note"
          property :attributedTo, String, desc: "The actor that posted it"
          property :to, Array, desc: "Public"
          property :cc, Array, desc: "The actor's followers"
          property :published, String, desc: "When it was posted (ISO 8601)"
          property :url, String, desc: "The software's public page"
          property :content, String, desc: "The post as HTML"
          property :attachment, Array, desc: "The cover image"
          property :tag, Array, desc: "Hashtags"
          property :"we:software", String, desc: "The software's name, with the other we: terms of /ap/context.jsonld (version, channel, platform, playUrl, imageUrl, assets, notes)"
        end
        returns code: 302, desc: "A browser asking for HTML goes to the public page"
        error code: 404, desc: "ActivityPub is off, or no post at this address"
        error code: 410, desc: "The post was deleted; the body is a Tombstone"
        # <tt>GET /ap/notes/:id</tt>: renders the +Note+
        # (WarpEngine::Feeds::ActivityPub::Documents.note), or 410 with a +Tombstone+
        # once it is deleted; a browser asking for HTML is redirected to the
        # public page. 404 for an unknown post.
        def show
          note = service.note(params[:id], deleted: true)
          return head(:not_found) if note.nil?

          document = Documents.note(note)
          return render_document(document, status: :gone) if document[:type] == "Tombstone"
          return redirect_to(document[:url], allow_other_host: true) if wants_html? && document[:url] != document[:id]

          render_document(document)
        end
      end
    end
  end
end
