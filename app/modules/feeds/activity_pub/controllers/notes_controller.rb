module WarpEngine
  module Feeds
    class ActivityPub
      # The posts.
      class NotesController < BaseController
        api :GET, "/ap/notes/:id", "A post"
        desc "Public: fediverse servers read a post by its address."
        param :id, :number, required: true, desc: "Post id"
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
