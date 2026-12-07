require "erb"
require "ipaddr"
require "json"
require "net/http"
require "resolv"
require "uri"

module WarpEngine
  module Feeds
    class ActivityPub
      # The requests this server makes to others: signed GETs of actors and
      # posts, signed POSTs to inboxes and WebFinger lookups. Only public
      # http(s) addresses are reached (Configuration#allow_private_hosts lifts
      # that), with Configuration#timeout.
      module Http
        # An answer: the HTTP +status+, the +body+ text and, for JSON, the parsed +json+.
        Response = ::Data.define(:status, :body, :json)

        # Raised when an address is not public, or a request fails or answers garbage.
        class Failed < Error; end

        module_function

        # Fetches the ActivityPub document at +url+, signed by +signer+ (a
        # WarpEngine::Feeds::ActivityPub::Actor with a key, or +nil+ for an unsigned request).
        # Returns the parsed Hash. Raises Failed for a non-public address, a
        # status other than 2xx or a body that is not a JSON object.
        def get_json(url, signer: nil)
          response = request(:get, url, signer: signer, accept: ACCEPT_TYPES.join(", "))
          raise Failed, "GET #{url}: HTTP #{response.status}" unless response.status.between?(200, 299)
          raise Failed, "GET #{url}: not a JSON object" unless response.json.is_a?(Hash)

          response.json
        end

        # Posts the activity +body+ (a JSON String) to the inbox +url+, signed by
        # the WarpEngine::Feeds::ActivityPub::Actor +signer+. Returns the Response. Raises Failed for
        # a non-public address or a network error.
        def post(url, body, signer:)
          request(:post, url, signer: signer, body: body, accept: CONTENT_TYPE)
        end

        # Looks up the handle <tt>user@domain</tt> by WebFinger. Returns the
        # address of its ActivityPub actor. Raises Failed when there is none.
        def webfinger(user, domain)
          resource = "acct:#{user}@#{domain}"
          url = "https://#{domain}/.well-known/webfinger?resource=#{ERB::Util.url_encode(resource)}"
          response = request(:get, url, signer: nil, accept: "application/jrd+json, application/json")
          raise Failed, "WebFinger #{resource}: HTTP #{response.status}" unless response.status == 200 && response.json.is_a?(Hash)

          link = Array(response.json["links"]).find { |entry| entry["rel"] == "self" && ACCEPT_TYPES.any? { |type| entry["type"].to_s.start_with?(type) } }
          link&.dig("href").presence || raise(Failed, "WebFinger #{resource}: no ActivityPub actor")
        end

        # Whether +url+ is an http(s) address whose host resolves only to public
        # addresses (any under Configuration#allow_private_hosts).
        def public_url?(url)
          uri = URI.parse(url.to_s)
          return false unless uri.is_a?(URI::HTTP) && uri.host.present?
          return true if ActivityPub.config.allow_private_hosts

          addresses = Resolv.getaddresses(uri.host)
          addresses.any? && addresses.none? { |address| Forks.private_address?(address) }
        rescue URI::InvalidURIError, IPAddr::InvalidAddressError
          false
        end

        # Sends one request and returns its Response. Raises Failed for a
        # non-public address or a network error.
        def request(method, url, signer:, accept:, body: nil)
          raise Failed, "#{url} is not a public address" unless public_url?(url)

          uri = URI.parse(url)
          request = method == :post ? Net::HTTP::Post.new(uri) : Net::HTTP::Get.new(uri)
          request["Accept"] = accept
          request["User-Agent"] = "WarpEngine/#{VERSION} (+#{ActivityPub.base_url})"
          sign(request, method, url, body, signer)
          request.body = body if body
          answer = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                                                       open_timeout: ActivityPub.config.timeout, read_timeout: ActivityPub.config.timeout) do |http|
            http.request(request)
          end
          Response.new(status: answer.code.to_i, body: answer.body.to_s, json: parse(answer.body))
        rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError, OpenSSL::SSL::SSLError, IOError => e
          raise Failed, "#{method.to_s.upcase} #{url}: #{e.class}: #{e.message}"
        end

        # Puts the signature headers of +signer+ on +request+; nothing without a signer.
        def sign(request, method, url, body, signer)
          return if signer.nil?

          Signature.sign(method: method.to_s.upcase, url: url, body: body, key_id: Documents.key_id(signer),
                         private_key: signer.private_key_pem).each { |name, value| request[name] = value }
        end

        # Returns the JSON in +text+, or +nil+ when it is not JSON.
        def parse(text)
          JSON.parse(text.to_s)
        rescue JSON::ParserError
          nil
        end
      end
    end
  end
end
