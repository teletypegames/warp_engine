require "uri"

module WarpEngine
  # ActivityPub: the catalog on the fediverse. Every visible software has an
  # actor (<tt>@name@domain</tt>, type +Service+) that posts a +Note+ when a
  # new stable or beta version is published; the catalog's own actor (type
  # +Application+) boosts every post and can follow other engines, whose
  # posts land in WarpEngine::ApRemoteRelease. The documents are built by
  # Documents, signed with Signature (draft-cavage HTTP Signatures), and sent
  # by WarpEngine::ActivityPubDeliveryService.
  #
  #   WarpEngine.configure do
  #     activity_pub do
  #       enabled true
  #       software_url "https://games.example/catalog/%{name}"
  #     end
  #   end
  #
  # Endpoints (drawn by ActivityPub.draw_routes, answering 404 while off):
  #
  # [<tt>GET /.well-known/webfinger?resource=acct:name@domain</tt>] the actor of a handle
  # [<tt>GET /ap/actors/:id</tt>]          an actor
  # [<tt>GET /ap/actors/:id/outbox</tt>]   its posts, newest first, paged
  # [<tt>GET /ap/actors/:id/followers</tt>] how many follow it
  # [<tt>GET /ap/actors/:id/featured</tt>] its newest post, pinned
  # [<tt>POST /ap/actors/:id/inbox</tt>, <tt>POST /ap/inbox</tt>] activities sent to us
  # [<tt>GET /ap/notes/:id</tt>]           a post
  # [<tt>GET /ap/notes/:id/activity</tt>]  the +Create+ of a post
  # [<tt>GET /.well-known/nodeinfo</tt>, <tt>GET /ap/nodeinfo/2.1</tt>] what this server is (NodeInfo 2.1)
  # [<tt>GET /ap/context.jsonld</tt>]      the JSON-LD context of the <tt>we:</tt> terms
  module ActivityPub
    # The media type of ActivityPub documents.
    CONTENT_TYPE = "application/activity+json".freeze

    # The media types a request for an ActivityPub document may accept.
    ACCEPT_TYPES = [ CONTENT_TYPE, "application/ld+json" ].freeze

    # The ActivityStreams public collection.
    PUBLIC = "https://www.w3.org/ns/activitystreams#Public".freeze

    # The namespace of the engine's own terms (<tt>we:version</tt>, ...).
    NAMESPACE = "https://teletypegames.org/ns/warp-engine#".freeze

    # How many items one outbox page holds.
    PAGE_SIZE = 20

    module_function

    # Returns the WarpEngine::ActivityPub::Configuration of the host.
    def config = WarpEngine.config.activity_pub

    # Whether ActivityPub is on and has a base URL.
    def enabled? = config.enabled? && base_url.present?

    # Returns the public base URL of the actors: Configuration#base_url, else
    # the host's site URL, without a trailing slash; +nil+ for none.
    def base_url = WarpEngine::Forks.normalize_url(config.base_url.presence || WarpEngine.config.site_url)

    # Returns the domain of the handles: Configuration#domain, else the host
    # of #base_url, downcased; +nil+ for none.
    def domain
      value = config.domain.presence || (base_url && URI.parse(base_url).host)
      value&.downcase
    rescue URI::InvalidURIError
      nil
    end

    # Returns the absolute URL of +path+ on #base_url; +path+ itself when it
    # is absolute already, +nil+ for a blank one.
    def absolute(path)
      text = path.to_s
      return nil if text.empty?
      return text if text.match?(%r{\Ahttps?://}i)

      "#{base_url}#{text.start_with?('/') ? '' : '/'}#{text}"
    end

    # Returns the address of the actor with the id +id+.
    def actor_url(id) = "#{base_url}/ap/actors/#{id}"

    # Returns the address of the post with the id +id+.
    def note_url(id) = "#{base_url}/ap/notes/#{id}"

    # Returns the shared inbox of this server.
    def shared_inbox_url = "#{base_url}/ap/inbox"

    # Returns the address of the JSON-LD context of the <tt>we:</tt> terms.
    def context_url = "#{base_url}/ap/context.jsonld"

    # Returns the public page of the software +name+: Configuration#software_url
    # with the name in it, or +nil+ when it is not set.
    def software_page(name)
      template = config.software_url.presence
      template && format(template, name: ERB::Util.url_encode(name.to_s))
    end

    # Returns the id of the local record the address +uri+ names, or +nil+:
    # with +kind+ +:actors+ an actor (<tt>/ap/actors/ID</tt>), with +:notes+
    # a post (<tt>/ap/notes/ID</tt>), on this server's #base_url.
    def local_id(uri, kind)
      text = uri.to_s.sub(/#.*\z/, "")
      match = text.match(%r{\A#{Regexp.escape(base_url.to_s)}/ap/#{kind}/(\d+)\z})
      match && match[1].to_i
    end

    # Returns the address of +value+, an ActivityPub reference: the String
    # itself, or the +id+ of an embedded object; +nil+ otherwise.
    def id_of(value)
      case value
      when String then value
      when Hash then value["id"].is_a?(String) ? value["id"] : nil
      end
    end

    # Returns the host of the URL +url+, downcased, or +nil+.
    def host_of(url)
      URI.parse(url.to_s).host&.downcase
    rescue URI::InvalidURIError
      nil
    end

    # Whether the domain +domain+ (or a parent domain of it) is blocked: in
    # Configuration#blocked_domains or a WarpEngine::ApBlockedDomain.
    def blocked?(domain)
      return false if domain.blank?

      names = Array(config.blocked_domains) + WarpEngine::ApBlockedDomain.pluck(:domain)
      names.any? { |name| domain == name || domain.end_with?(".#{name}") }
    end

    # Draws the ActivityPub routes into the engine's routes (+mapper+). They
    # are always drawn; the controllers answer 404 while ActivityPub is off.
    def draw_routes(mapper)
      mapper.get ".well-known/webfinger", to: "activity_pub/webfingers#show", format: false
      mapper.get ".well-known/nodeinfo", to: "activity_pub/nodeinfos#index", format: false
      mapper.scope "ap", module: "activity_pub", as: "activity_pub", format: false do
        mapper.get  "context.jsonld",          to: "contexts#show"
        mapper.get  "nodeinfo/2.1",            to: "nodeinfos#show"
        mapper.post "inbox",                   to: "inboxes#create"
        mapper.get  "actors/:id",              to: "actors#show", constraints: { id: /\d+/ }
        mapper.get  "actors/:id/outbox",       to: "outboxes#show", constraints: { id: /\d+/ }
        mapper.get  "actors/:id/followers",    to: "followers#show", constraints: { id: /\d+/ }
        mapper.get  "actors/:id/featured",     to: "featured#show", constraints: { id: /\d+/ }
        mapper.post "actors/:id/inbox",        to: "inboxes#create", constraints: { id: /\d+/ }
        mapper.get  "notes/:id",               to: "notes#show", constraints: { id: /\d+/ }
        mapper.get  "notes/:id/activity",      to: "activities#show", constraints: { id: /\d+/ }
      end
    end
  end
end

require "warp_engine/activity_pub/configuration"
require "warp_engine/activity_pub/handle"
require "warp_engine/activity_pub/signature"
require "warp_engine/activity_pub/content"
require "warp_engine/activity_pub/documents"
require "warp_engine/activity_pub/http"
