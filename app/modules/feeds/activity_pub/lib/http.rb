require "hailing_frequencies/http"

module WarpEngine
  module Feeds
    class ActivityPub
      # The requests this server makes to others, through
      # HailingFrequencies::Http with this engine's #client: signed GETs of
      # actors and posts, signed POSTs to inboxes and WebFinger lookups. Only
      # public http(s) addresses are reached (Configuration#allow_private_hosts
      # lifts that), with Configuration#timeout. A failure is raised as this
      # engine's Failed.
      module Http
        # An answer: the HTTP +status+, the +body+ text and, for JSON, the parsed +json+.
        Response = HailingFrequencies::Http::Response

        # The key of a WarpEngine::Feeds::ActivityPub::Actor the way
        # HailingFrequencies::Http signs with it: +key_id+ and +private_key_pem+.
        class Signer < ::Data.define(:key_id, :private_key_pem); end

        # Raised when an address is not public, or a request fails or answers garbage.
        class Failed < Error; end

        module_function

        # Fetches the ActivityPub document at +url+, signed by +signer+ (a
        # WarpEngine::Feeds::ActivityPub::Actor with a key, or +nil+ for an unsigned request).
        # Returns the parsed Hash. Raises Failed for a non-public address, a
        # status other than 2xx or a body that is not a JSON object.
        def get_json(url, signer: nil)
          translate { HailingFrequencies::Http.get_json(url, signer: signer_of(signer), client: client) }
        end

        # Posts the activity +body+ (a JSON String) to the inbox +url+, signed by
        # the WarpEngine::Feeds::ActivityPub::Actor +signer+. Returns the Response. Raises Failed for
        # a non-public address or a network error.
        def post(url, body, signer:)
          translate { HailingFrequencies::Http.post(url, body, signer: signer_of(signer), client: client) }
        end

        # Looks up the handle <tt>user@domain</tt> by WebFinger. Returns the
        # address of its ActivityPub actor. Raises Failed when there is none.
        def webfinger(user, domain) = translate { HailingFrequencies::Http.webfinger(user, domain, client: client) }

        # Whether +url+ is an http(s) address whose host resolves only to public
        # addresses (any under Configuration#allow_private_hosts).
        def public_url?(url) = HailingFrequencies::Http.public_url?(url, client: client)

        # The settings of this engine's requests: its +User-Agent+,
        # Configuration#timeout, Configuration#allow_private_hosts and the
        # private ranges of WarpEngine::Feeds::Forks.
        def client
          HailingFrequencies::Http::Client.new(user_agent: "WarpEngine/#{VERSION} (+#{ActivityPub.base_url})", timeout: ActivityPub.config.timeout,
                                               allow_private_hosts: ActivityPub.config.allow_private_hosts,
                                               private_address: Forks.method(:private_address?))
        end

        # The Signer of the WarpEngine::Feeds::ActivityPub::Actor +actor+, or +nil+ without one.
        def signer_of(actor) = actor && Signer.new(key_id: Documents.key_id(actor), private_key_pem: actor.private_key_pem)

        # Runs the block and returns its value, raising a
        # HailingFrequencies::Http::Failed as Failed with its message.
        def translate
          yield
        rescue HailingFrequencies::Http::Failed => e
          raise Failed, e.message
        end
      end
    end
  end
end
