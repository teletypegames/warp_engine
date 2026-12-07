module WarpEngine
  module ActivityPub
    # Base of the ActivityPub endpoints (WarpEngine::ActivityPub): answers
    # 404 while ActivityPub is off and renders documents as
    # <tt>application/activity+json</tt>.
    class BaseController < WarpEngine::ApiController
      resource_description do
        short "ActivityPub"
      end

      before_action :require_activity_pub

      private

      def require_activity_pub
        head :not_found unless WarpEngine::ActivityPub.enabled?
      end

      def render_document(document, status: :ok)
        render json: document, status: status, content_type: WarpEngine::ActivityPub::CONTENT_TYPE
      end

      def wants_html?
        accept = request.headers["Accept"].to_s
        accept.include?("text/html") && WarpEngine::ActivityPub::ACCEPT_TYPES.none? { |type| accept.include?(type) }
      end

      def page_param = params[:page].present? ? [ params[:page].to_i, 1 ].max : nil

      def service = @service ||= WarpEngine::ActivityPub::CatalogService.new

      def served_actor = @served_actor ||= service.actor(params[:id])
    end
  end
end
