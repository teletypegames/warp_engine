module WarpEngine
  module Feeds
    class ActivityPub
      # The inboxes: an actor's own and the shared one take the same activities.
      class InboxesController < BaseController
        api :POST, "/ap/inbox", "Send an activity (shared inbox)"
        desc "Public, signed: fediverse servers deliver follows, likes, boosts and deletes here. Requests carry an HTTP signature."
        api :POST, "/ap/actors/:id/inbox", "Send an activity to an actor"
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
          names.to_h { |name| [ name, request.headers[name] ] }.merge("host" => request.headers["Host"] || request.host_with_port).compact
        end
      end
    end
  end
end
