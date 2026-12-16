module WarpEngine
  module Feeds
    class ActivityPub
      # Another engine's catalog actor that the catalog's own actor follows,
      # kept by HailingFrequencies (table +hf_followings+): its +actor_uri+,
      # +handle+ and +inbox+, the +status+ of the follow (+pending+ until it
      # accepts), the +follow_uri+ of our +Follow+ and the +last_error+. The
      # engine's address (+engine_url+) is the origin of the actor's. Its posts
      # become WarpEngine::Feeds::ActivityPub::RemoteRelease records.
      class RemoteFollow < HailingFrequencies::Following
        # The statuses of a follow.
        STATUSES = HailingFrequencies::Following::STATES

        alias_attribute :actor_uri, :uri
        alias_attribute :status, :state

        scope :of_engine, -> { where(actor_id: Actor.instances.select(:id)) }
        scope :accepted, -> { of_engine.where(state: "accepted") }

        # Returns the address of the +Follow+ we sent.
        def follow_uri = activity_uri

        # Returns the origin of the followed actor's address
        # (<tt>https://games.example</tt>), the address of its engine.
        def engine_url
          address = URI.parse(uri.to_s)
          "#{address.scheme}://#{address.host}#{":#{address.port}" unless address.port == address.default_port}"
        rescue URI::InvalidURIError
          nil
        end

        # Returns the kept releases its engine posted.
        def remote_releases = RemoteRelease.kept.of_engine(engine_url)

        ActiveSupport.run_load_hooks(:warp_engine_ap_remote_follow, self)
      end
    end
  end
end
