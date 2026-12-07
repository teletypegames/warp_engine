module WarpEngine
  module Admin
    # The Admin API: everything the WarpEngine admin does, for programs, under
    # <tt>/api/admin/v2</tt>. Operations are declared once in the Definitions modules
    # and served three ways: as JSON over HTTP, as an OpenAPI 3.1 document (OpenApi,
    # with an optional Redoc page from DocsPage) and as MCP tools (Mcp).
    #
    # It is off by default; the host turns it on in the initializer:
    #
    #   WarpEngine.configure do
    #     admin_api do
    #       enable
    #     end
    #   end
    #
    # Callers authenticate with a bearer application token carrying admin scopes
    # (Scopes), or through the host's own Authenticator.
    module Api
      # The major version of the Admin API, also in the URL prefix and the OpenAPI <tt>x-api-version</tt>.
      VERSION = 2

      # The response header that carries the Admin API version.
      HEADER = "WarpEngine-Admin-Api".freeze

      # The host's WarpEngine::Admin::Api::Configuration, from <tt>WarpEngine.config.admin_api</tt>.
      def self.config
        WarpEngine.config.admin_api
      end

      # The URL prefix every Admin API route lives under: Operation::PREFIX.
      def self.url_path
        WarpEngine::Admin::Api::Operation::PREFIX
      end
    end
  end
end
