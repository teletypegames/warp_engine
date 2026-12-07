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
    class BaseController < WarpEngine::ApiController
      wrap_parameters false

      before_action :set_admin_api_header
      before_action :require_enabled!

      rescue_from WarpEngine::Admin::Api::Error, with: :render_admin_error

      private

      def admin_config = WarpEngine::Admin::Api.config

      def set_admin_api_header
        response.headers[WarpEngine::Admin::Api::HEADER] = WarpEngine::Admin::Api::VERSION.to_s
      end

      def require_enabled!
        raise WarpEngine::Admin::Api::Error.not_found unless admin_config.enabled?
      end

      def current_principal
        return @current_principal if defined?(@current_principal)

        @current_principal = WarpEngine::Admin::Api::Authenticator.call(request)
      end

      def authenticate!
        raise WarpEngine::Admin::Api::Error.unauthorized if current_principal.nil?

        throttle!
      end

      def throttle!
        return unless WarpEngine::Admin::Api::RateLimiter.exceeded?(current_principal)

        raise WarpEngine::Admin::Api::Error.new(
          429, "Too many requests",
          headers: { "Retry-After" => WarpEngine::Admin::Api::RateLimiter.retry_after.to_s }
        )
      end

      def render_admin_error(error)
        error.headers.each { |name, value| response.headers[name] = value }
        render json: error.body, status: error.status
      end

      def engine_base_url = "#{request.base_url}#{request.script_name}"
      def server_url = "#{engine_base_url}#{WarpEngine::Admin::Api.url_path}"
    end
  end
end
