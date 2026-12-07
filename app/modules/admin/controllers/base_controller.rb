module WarpEngine
  module Admin
    # Base controller of the Admin API.
    #
    # Every response carries the Admin API version header
    # (WarpEngine::Admin::Api::HEADER). Responds 404 for everything while the Admin
    # API is disabled. A raised WarpEngine::Admin::Api::Error is rendered as its
    # JSON body with its status and headers. Subclasses call the private
    # +authenticate!+, which requires an admin bearer token
    # (WarpEngine::Admin::Api::Authenticator, 401 without one) and applies the
    # rate limit (429 with <tt>Retry-After</tt>).
    class BaseController < ApiController
      wrap_parameters false

      before_action :set_admin_api_header
      before_action :require_enabled!

      rescue_from Api::Error, with: :render_admin_error

      private

      def admin_config = Api.config

      def set_admin_api_header
        response.headers[Api::HEADER] = Api::VERSION.to_s
      end

      def require_enabled!
        raise Api::Error.not_found unless admin_config.enabled?
      end

      def current_principal
        return @current_principal if defined?(@current_principal)

        @current_principal = Api::Authenticator.call(request)
      end

      def authenticate!
        raise Api::Error.unauthorized if current_principal.nil?

        throttle!
      end

      def throttle!
        return unless Api::RateLimiter.exceeded?(current_principal)

        raise Api::Error.new(
          429, "Too many requests",
          headers: { "Retry-After" => Api::RateLimiter.retry_after.to_s }
        )
      end

      def render_admin_error(error)
        error.headers.each { |name, value| response.headers[name] = value }
        render json: error.body, status: error.status
      end

      def engine_base_url = "#{request.base_url}#{request.script_name}"
      def server_url = "#{engine_base_url}#{Api.url_path}"
    end
  end
end
