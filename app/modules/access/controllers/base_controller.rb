module WarpEngine
  class Access
    # Base controller of the device sign-in endpoints under <tt>/api/auth/device</tt>.
    #
    # Responds 404 <tt>{ "error": "Not found" }</tt> when the sign-in asked for
    # is not configured (no client identity for a catalog client, no Admin API
    # for a tool), and gives subclasses a WarpEngine::Access::DeviceGrantService
    # through the private +service+ helper.
    class BaseController < WarpEngine::ApiController
      rescue_from WarpEngine::Access::DeviceGrantService::NotConfigured do
        render json: { error: "Not found" }, status: :not_found
      end

      private

      def service
        @service ||= WarpEngine::Access::DeviceGrantService.new
      end
    end
  end
end
