module WarpEngine
  module Feeds
    # Tells a developer tool what answers at this address before it signs in:
    # <tt>GET /.well-known/warp-engine</tt>, public. An editor extension probing
    # a port on its own machine learns from it that a WarpEngine runs there,
    # whether it is a local engine (WarpEngine::Configuration#profile) and how to
    # sign in to it; a remote engine tells whether it takes syncs and how a peer
    # pairs with it.
    class WellKnownController < ApiController
      resource_description do
        short "What this engine is, for developer tools"
      end

      # How a tool signs in, by profile.
      SIGN_IN = { server: %w[tool-sign-in], local: %w[token-file] }.freeze

      api :GET, "/.well-known/warp-engine", "What this engine is"
      desc "Public: a developer tool asks it before it signs in, and an engine asks it before it follows this one over ActivityPub."
      returns code: 200, desc: %(JSON: {"engine": "warp-engine", "version": ..., "profile": "server" | "local", ...})
      # <tt>GET /.well-known/warp-engine</tt>.
      #
      # Renders the engine, its version and catalog API version, its name, its
      # profile and sign-in, where the Admin API is (+nil+ when it is off),
      # whether an admin web UI is loaded, and the sync settings a tool needs:
      # whether this engine takes syncs (+inbound+), who may pair with it
      # (+pairing+: <tt>"admin"</tt> or <tt>"anyone"</tt>, +nil+ while inbound is
      # off), whether it keeps per-peer channels and sends images (+features+)
      # and the engine it means to sync to (+target+).
      def show
        render json: {
          engine:   "warp-engine",
          version:  VERSION,
          api:      API_VERSION,
          name:     name,
          profile:  engine_config.profile.to_s,
          signIn:   SIGN_IN.fetch(engine_config.profile),
          adminApi: (Admin::Api.url_path if Admin::Api.config.enabled?),
          admin:    defined?(::ActiveAdmin) ? true : false,
          sync:     sync_block
        }
      end

      private

      def sync_block
        inbound = WarpEngine::Feeds::Sync.config.inbound
        { inbound: inbound.enabled?, pairing: inbound.enabled? ? inbound.pairing.to_s : nil,
          features: %w[peer-channels images pairing], target: engine_config.sync_target.presence }
      end

      def engine_config = WarpEngine.config

      def name
        engine_config.store_name.to_s.strip.presence || request.host
      end
    end
  end
end
