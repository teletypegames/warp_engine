module WarpEngine
  module Feeds
    class ActivityPub
      # The inboxes: an actor's own and the shared one take the same activities.
      class InboxesController < BaseController
        api :POST, "/ap/inbox", "Send an activity (shared inbox)"
        desc "Public, signed: fediverse servers deliver follows, likes, boosts and deletes here. Requests carry an HTTP signature."
        api :POST, "/ap/actors/:id/inbox", "Send an activity to an actor"
        param :id, :number, required: false, desc: "The number in the actor's address (the actor's own inbox)"
        returns code: 202, desc: "Taken" do
          property :status, String, desc: "What was done with it"
        end
        error code: 400, desc: "Not an activity, or not JSON"
        error code: 401, desc: "No signature, or it does not match the sender's key"
        error code: 403, desc: "The sender's domain is blocked"
        error code: 404, desc: "ActivityPub is off"
        error code: 429, desc: "The sender's domain is over the inbox limit"
        # <tt>POST /ap/inbox</tt> and <tt>POST /ap/actors/:id/inbox</tt>: hands
        # the request to WarpEngine::Feeds::ActivityPub::InboxService#receive and renders
        # its status (202, or 400, 401, 403, 429) with
        # <tt>{ "status": ... }</tt>.
        def create
          result = InboxService.new.receive(body: request.raw_post, headers: signed_headers,
                                                                   method: request.method, path: request.fullpath)
          render json: { status: result.message }, status: result.status
        end

        private

        def signed_headers
          names = %w[signature date digest host content-type content-length]
          headers = names.to_h do |name|
            pair = [ name, request.headers[name] ] #: [String, String?]
            pair
          end
          headers.merge("host" => request.headers["Host"] || request.host_with_port).compact
        end
      end
    end
  end
end
