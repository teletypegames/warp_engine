module WarpEngine
  module Feeds
    class ActivityPub
      # The ActivityPub settings of the host, set in the <tt>activity_pub</tt>
      # block of <tt>WarpEngine.configure</tt>
      # (WarpEngine::Configuration::ActivityPubDSL) and read through
      # WarpEngine::Feeds::ActivityPub.config. Off by default.
      class Configuration
        # The release channels a post may go out for: never +dev+.
        CHANNELS = (Catalog::ReleaseChannel::ALL - [ Catalog::ReleaseChannel::DEV ]).freeze

        # The handles no software actor may take, besides #instance_handle and #reserved_handles.
        BUILTIN_RESERVED = %w[admin ap api root www].freeze

        # The text of a post, one paragraph a line; see ActivityPub::Content for the placeholders.
        DEFAULT_TEMPLATE = <<~TEXT.freeze
          %{title} %{version} is out for %{platform}.
          %{beta}
          %{summary}
          Play: %{play_url}
          More: %{url}
          %{hashtags}
        TEXT

        # [enabled]             serve the actors and send posts (default +false+)
        # [base_url]            the public base URL of the actors (default +nil+: WarpEngine::Configuration#site_url)
        # [domain]              the domain of the handles, <tt>@name@domain</tt> (default +nil+: the host of #base_url)
        # [channels]            the release channels a post goes out for, among CHANNELS (default both)
        # [instance_handle]     the handle of the catalog's own actor, which boosts every post (default <tt>catalog</tt>)
        # [instance_name]       its display name (default +nil+: WarpEngine::Configuration#store_name, else the domain)
        # [reserved_handles]    handles no software takes, e.g. an account the host keeps elsewhere (default empty)
        # [software_url]        the public page of a software, a format string with <tt>%{name}</tt>
        #                       (default +nil+: the actor's own address)
        # [note_template]       the text of a post (default DEFAULT_TEMPLATE)
        # [hashtags]            hashtags every post carries besides the platform and category (default empty)
        # [hashtag_tags]        named tag keys (WarpEngine::Catalog::Tags) whose value a post carries as a hashtag,
        #                       made of the value's badge label (default empty)
        # [blocked_domains]     domains whose follows are refused and whose activities are dropped (default empty;
        #                       the Admin API adds more)
        # [inbox_requests_per_minute] how many inbox requests one domain may send in a minute (default 120)
        # [delivery_retention_days]   how long the delivery log is kept (default 30)
        # [timeout]             seconds one request to another server may take (default 10)
        # [follow_engines]      take the posts of the engines this one follows (WarpEngine::Feeds::ActivityPub::RemoteFollow;
        #                       default +true+)
        # [allow_private_hosts] treat private and loopback addresses as public, for servers tried side by side
        #                       on one machine (default +false+)
        # [on_reply]            what gets a reply to a post: anything that answers +call+ with a
        #                       WarpEngine::Feeds::ActivityPub::Reply, called from a job (default +nil+: replies are dropped)
        attr_accessor :enabled, :base_url, :domain, :channels, :instance_handle, :instance_name, :reserved_handles,
                      :software_url, :note_template, :hashtags, :hashtag_tags, :blocked_domains, :inbox_requests_per_minute,
                      :delivery_retention_days, :timeout, :follow_engines, :allow_private_hosts, :on_reply

        # Sets the defaults.
        def initialize
          @enabled                   = false
          @base_url                  = nil
          @domain                    = nil
          @channels                  = CHANNELS.dup
          @instance_handle           = "catalog"
          @instance_name             = nil
          @reserved_handles          = []
          @software_url              = nil
          @note_template             = DEFAULT_TEMPLATE
          @hashtags                  = []
          @hashtag_tags              = []
          @blocked_domains           = []
          @inbox_requests_per_minute = 120
          @delivery_retention_days   = 30
          @timeout                   = 10
          @follow_engines            = true
          @allow_private_hosts       = false
          @on_reply                  = nil
        end

        # Whether ActivityPub is on.
        def enabled? = enabled == true

        # Checks the settings. Raises ArgumentError for a channel outside
        # CHANNELS or an instance handle that is not a valid handle. Returns
        # the warnings worth logging.
        def validate!
          unknown = Array(channels).map(&:to_s) - CHANNELS
          raise ArgumentError, "activity_pub channels must be among #{CHANNELS.inspect}, not #{unknown.inspect}" if unknown.any?
          raise ArgumentError, "activity_pub instance_handle #{instance_handle.inspect} is not a valid handle" unless Handle.valid?(instance_handle)
          raise ArgumentError, "activity_pub on_reply must answer call" unless on_reply.nil? || on_reply.respond_to?(:call)

          warnings = [] #: Array[String]
          warnings << "activity_pub: no base_url (nor site_url) is set, so no actor is served" if enabled? && ActivityPub.base_url.blank?
          warnings
        end
      end
    end
  end
end
