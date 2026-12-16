module WarpEngine
  module Feeds
    class ActivityPub
      # The +Create+ activity of a post.
      class ActivitiesController < BaseController
        api :GET, "/ap/notes/:id/activity", "The Create of a post"
        desc "Public: the activity that brought a post, by its address."
        param :id, :number, required: true, desc: "The number in the post's address (/ap/notes/:id)"
        returns code: 200, desc: "The Create activity (application/activity+json)" do
          property :id, String, desc: "Its address"
          property :type, String, desc: "Create"
          property :actor, String, desc: "The actor that posted it"
          property :published, String, desc: "When it was posted (ISO 8601)"
          property :object, Hash, desc: "The Note, as GET /ap/notes/:id gives it"
        end
        error code: 404, desc: "ActivityPub is off, or no kept post at this address"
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
