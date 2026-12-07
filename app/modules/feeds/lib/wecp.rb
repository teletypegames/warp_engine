module WarpEngine
  module Feeds
    # The engine's own feed: the WarpEngine Catalog Protocol, the JSON
    # catalog API under <tt>/api</tt> with the files under <tt>/file</tt> and
    # <tt>/api/download</tt>. It is always on and takes no configuration. It is
    # the one feed without a WarpEngine::Catalog::Selection: its controllers
    # (WarpEngine::Catalog::SoftwareController and the rest) decide visibility per
    # caller through the access policy, so it alone knows a subject, a sign-in
    # and a gated title.
    #
    # Endpoints (drawn by Wecp.draw_routes):
    #
    # [<tt>GET /api/service</tt>]                 the service descriptor
    # [<tt>POST /api/auth/device</tt>, <tt>POST /api/auth/device/token</tt>, <tt>DELETE /api/auth/token</tt>]
    #                                             the device sign-in
    # [<tt>GET /api/software</tt>]                the catalog, with +highlighted+, +facets+ and +vocabulary+ beside it
    # [<tt>GET /api/stores</tt>]                  the store registry (WarpEngine::Clients::StoreRegistry)
    # [<tt>GET /api/remote_releases</tt>]       the releases of the engines this one follows (WarpEngine::ActivityPub)
    # [<tt>GET /api/download?path=</tt>]          a file, counted
    # [<tt>GET /file/*path</tt>]                  a file or a web build
    # [<tt>GET /play/:name/:version(/:binding)</tt>] the web player page of a release in a runtime
    class Wecp < Base
      include Dynamic

      class << self
        # Returns +wecp+.
        def type_name = "wecp"

        # Draws the catalog API into the engine's routes (+mapper+). The
        # routes take no constraint: the feed is always on.
        def draw_routes(mapper)
          mapper.scope "api", as: "api" do
            mapper.get "service", to: "feeds/service#show"

            mapper.scope "auth", as: "auth" do
              mapper.post   "device",       to: "access/devices#create"
              mapper.post   "device/token", to: "access/device_tokens#create"
              mapper.delete "token",        to: "access/tokens#destroy"
            end

            mapper.get "software",             to: "catalog/software#index"
            mapper.get "software/highlighted", to: "catalog/software_highlighted#show"
            mapper.get "software/facets",      to: "catalog/software_facets#show"
            mapper.get "software/vocabulary",  to: "catalog/software_vocabulary#show"
            mapper.get "remote_releases",       to: "activity_pub/remote_releases#index"
            mapper.get "download",             to: "catalog/downloads#show"
            mapper.get "stores",               to: "clients/stores#index", as: :stores
            client_key = { client: Regexp.union(WarpEngine::Clients.keys) }
            mapper.get "stores/:client/install.sh",  to: "clients/installers#show", format: false, constraints: client_key
            mapper.get "stores/:client/config.json", to: "clients/configs#show", format: false, constraints: client_key
            mapper.get "stores/:client/release",     to: "clients/releases#show", format: false, constraints: client_key
          end

          mapper.get "file/*path", to: "catalog/files#show", format: false, as: :file
          mapper.get "play/:name/:version(/:binding)", to: "platform/play#show", format: false, as: :play,
                                                       constraints: { name: %r{[^/]+}, version: %r{[^/]+}, binding: %r{[^/]+} }
          mapper.get "play-preview/:platform(/:binding)", to: "platform/play#preview", format: false, as: :play_preview,
                                                          constraints: { platform: %r{[^/]+}, binding: %r{[^/]+} }
        end
      end

      # Creates the feed under the key +wecp+; it has no options.
      def initialize(key = self.class.type_name, options = {})
        super
      end

      # Returns the API shape version (WarpEngine::API_VERSION), the
      # +version+ of the descriptor.
      def contract_version = WarpEngine::API_VERSION

      # Returns no lines: the catalog API lists every visible title.
      def report = []
    end
  end
end
