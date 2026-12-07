module WarpEngine
  module Feeds
    class ActivityPub
      # The +Create+ activity of a post.
      class ActivitiesController < BaseController
        api :GET, "/ap/notes/:id/activity", "The Create of a post"
        desc "Public: the activity that brought a post, by its address."
        param :id, :number, required: true, desc: "Post id"
        # <tt>GET /ap/notes/:id/activity</tt>: renders the +Create+
        # (WarpEngine::Feeds::ActivityPub::Documents.create). 404 for an unknown or deleted post.
        def show
          note = service.note(params[:id])
          return head(:not_found) if note.nil?

          render_document(Documents.create(note))
        end
      end
    end
  end
end
