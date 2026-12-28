module WarpEngine
  module Feeds
    # The public service descriptor a client reads before anything else.
    class ServiceController < ApiController
      resource_description do
        short "Service descriptor"
      end

      api :GET, "/api/service", "What this WarpEngine deployment offers"
      desc <<~DESC
        Public on purpose: a client reads this *before* it can have a credential.

        `auth` is null where the host has configured no client identity — the catalog is
        open, there is nobody to sign in as, and a client should not offer to. Where it is
        present, `auth.device` describes the device authorization grant a client with no
        browser of its own uses to sign in.

        `catalog.gated` says whether any title here can require an entitlement. A client
        can render a store that never gates differently from one that sometimes does,
        without having to read the whole catalog first to find out.

        `languages` lists the languages of the vocabulary's labels: a client asks for one with
        `GET /api/software/vocabulary?lang=`.

        `admin` is null unless the host turned the Admin API on. Where present it names the
        Admin API's version and addresses; what lives there needs an admin token.

        `feeds` lists every public way the catalog leaves the engine or comes into it: this API
        (`wecp`), each directory (`directory`), the dynamic feeds such as `assembly64`, the fork
        links (`forks`) and, while it is on, the fediverse (`activity_pub`). Each has its `key`,
        `type`, `audience` (always `public` here; the trusted sync feed is listed only in the Admin
        API), `capabilities` (a subset of `static`, `dynamic`, `pushing`, `receiving`, `publishing`,
        in that order), `version` (the version of the feed's own contract: the API version for `wecp`, the
        index format for a directory, 1 for the others) and `platforms`, and what its type adds (a
        directory its `kinds`, `layout`, `index` file and the `urls` it is served at; an
        Assembly64 feed its `hosts`, `path` and `repo`; `forks` whether it `announce`s and
        `accepts`, and its `engineUrl`; `activity_pub` its handle `domain` and the `instance` actor).

        `stores` is null where the host turned the store registry off; otherwise its `url`
        is the registry a graphical client offers stores from.

        `forks` is null unless the host takes fork announcements; where present, `engineUrl` is the
        address forks name as their parent and `announcements` says `POST /api/forks` is open.
      DESC
      returns code: 200, desc: "The descriptor" do
        property :engine, String, desc: "Always 'warp_engine'"
        property :version, String, desc: "Engine version, same value as the WarpEngine-Version header"
        property :api, Hash, desc: "The JSON shape and the catalog's paging" do
          property :version, Integer, desc: "Shape version every catalog envelope also carries"
          property :catalog, Hash, desc: "Paging" do
            property :pageSize, Integer, desc: "Entries per page when a client asks for a page without saying how many"
            property :maxPageSize, Integer, desc: "The most a client may ask for"
          end
        end
        property :catalog, Hash, desc: "Catalog properties" do
          property :gated, :boolean, desc: "Whether titles here can require an entitlement"
        end
        property :languages, Hash, desc: "The languages of the vocabulary's texts" do
          property :default, String, desc: "The language served without a `lang`"
          property :available, Array, desc: "Every language, the default first"
        end
        property :auth, Hash, desc: "How to sign in, or null where there is no sign-in"
        property :admin, Hash, desc: "The Admin API, or null where it is off" do
          property :version, Integer, desc: "Admin API version (WarpEngine::Admin::Api::VERSION)"
          property :url, String, desc: "Base address of the Admin API"
          property :openapiUrl, String, desc: "Its OpenAPI 3.1 document"
          property :mcpUrl, String, desc: "Its MCP endpoint, or null where MCP is off"
          property :schemes, Array, desc: "Authorization schemes; always bearer"
        end
        property :stores, Hash, desc: "The store registry, or null where it is off" do
          property :url, String, desc: "Address of GET /api/stores"
        end
        property :forks, Hash, desc: "Fork announcements, or null where they are off" do
          property :announcements, :boolean, desc: "Whether POST /api/forks takes announcements"
          property :engineUrl, String, desc: "The base URL forks name as their parent"
        end
        property :feeds, Array, desc: "The feeds of this deployment, the catalog API first" do
          property :key, String, desc: "The feed key"
          property :type, String, desc: "wecp, directory, assembly64, forks, activity_pub or a type the host registered"
          property :audience, String, desc: "Always public here"
          property :capabilities, Array, desc: "A subset of static, dynamic, pushing, receiving, publishing, in that order"
          property :version, Integer, desc: "The version of the feed's own contract"
          property :platforms, Array, desc: "The platforms it carries; empty for all"
        end
      end
      # <tt>GET /api/service</tt>.
      #
      # Renders what this deployment offers: the engine name and version, the API
      # shape version and catalog paging limits, whether the catalog is gated, the
      # +languages+ of the vocabulary (WarpEngine::Languages), the
      # device sign-in endpoints (+auth+, +null+ without client identity), the
      # Admin API addresses (+admin+, +null+ while it is off) and the feed
      # descriptors (WarpEngine::Feeds.descriptors) and the store registry
      # address (+stores+, +null+ while it is off).
      # Needs no credential.
      def show
        render json: {
          engine:  "warp_engine",
          version: VERSION,
          api: {
            version: API_VERSION,
            catalog: {
              pageSize:    WarpEngine.config.catalog_page_size.to_i,
              maxPageSize: WarpEngine.config.catalog_max_page_size.to_i
            }
          },
          catalog: { gated: !Access::Policy.open? },
          languages: { default: Languages.default, available: Languages.available },
          auth:    auth_descriptor,
          admin:   admin_descriptor,
          stores:  Clients::StoreRegistry.enabled? ? { url: warp_engine.api_stores_url } : nil,
          forks:   WarpEngine::Feeds::Forks.accept_announcements? ? { announcements: true, engineUrl: WarpEngine::Feeds::Forks.engine_url } : nil,
          feeds: Feeds.descriptors
        }
      end

      private

      def admin_descriptor
        config = WarpEngine.config.admin_api
        return nil unless config.enabled?

        {
          version:    Admin::Api::VERSION,
          url:        "#{request.base_url}#{request.script_name}#{Admin::Api.url_path}",
          openapiUrl: warp_engine.api_admin_openapi_url,
          mcpUrl:     config.mcp? ? warp_engine.api_admin_mcp_url : nil,
          schemes:    [ "bearer" ]
        }
      end

      def auth_descriptor
        return nil unless WarpEngine.identity_configured?

        service = Access::DeviceGrantService.new
        {
          schemes: [ "bearer" ],
          device: {
            authorizeUrl:    warp_engine.api_auth_device_url,
            tokenUrl:        warp_engine.api_auth_device_token_url,
            revokeUrl:       warp_engine.api_auth_token_url,
            verificationUrl: service.verification_url(base_url: request.base_url),
            interval:        WarpEngine.config.device_code_interval.to_i
          }
        }
      end
    end
  end
end
