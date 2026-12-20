module WarpEngine
  class Configuration
    # The <tt>activity_pub do ... end</tt> block of
    # WarpEngine::Configuration::DSL; every method writes one setting of
    # WarpEngine::Feeds::ActivityPub::Configuration.
    #
    #   activity_pub do
    #     enabled true
    #     base_url "https://games.example"
    #     software_url "https://games.example/catalog/%{name}"
    #     reserved_handles %w[studio]
    #     blocked_domains %w[spam.example]
    #   end
    class ActivityPubDSL
      # Creates a DSL writing into the WarpEngine::Feeds::ActivityPub::Configuration +settings+.
      def initialize(settings)
        @settings = settings
      end

      # Turns ActivityPub on (or off with +false+).
      def enabled(value = true) = @settings.enabled = value

      # Sets the public base URL of the actors.
      def base_url(value) = @settings.base_url = value.to_s

      # Sets the domain of the handles.
      def domain(value) = @settings.domain = value.to_s

      # Sets the release channels a post goes out for, as arguments or one Array.
      def channels(*names) = @settings.channels = names.flatten.map(&:to_s).uniq

      # Sets the handle of the catalog's own actor.
      def instance_handle(value) = @settings.instance_handle = value.to_s

      # Sets the display name of the catalog's own actor.
      def instance_name(value) = @settings.instance_name = value.to_s

      # Sets the handles no software takes, as arguments or one Array.
      def reserved_handles(*names) = @settings.reserved_handles = names.flatten.map { |name| name.to_s.downcase }.uniq

      # Sets the public page of a software, a format string with <tt>%{name}</tt>.
      def software_url(value) = @settings.software_url = value.to_s

      # Sets the text of a post (see WarpEngine::Feeds::ActivityPub::Content).
      def note_template(value) = @settings.note_template = value.to_s

      # Sets the hashtags every post carries, as arguments or one Array.
      def hashtags(*names) = @settings.hashtags = names.flatten.map(&:to_s).uniq

      # Sets the named tags whose value a post carries as a hashtag (its badge
      # label), as arguments or one Array of tag keys.
      #
      #   hashtag_tags :origin
      def hashtag_tags(*keys) = @settings.hashtag_tags = keys.flatten.map(&:to_s).uniq

      # Sets the domains whose follows are refused, as arguments or one Array.
      def blocked_domains(*names) = @settings.blocked_domains = names.flatten.map { |name| name.to_s.downcase }.uniq

      # Sets how many inbox requests one domain may send in a minute.
      def inbox_requests_per_minute(value) = @settings.inbox_requests_per_minute = value.to_i

      # Sets how many days the delivery log is kept.
      def delivery_retention_days(value) = @settings.delivery_retention_days = value.to_i

      # Sets the seconds one request to another server may take.
      def timeout(value) = @settings.timeout = value.to_i

      # Takes the posts of the engines this one follows (or not with +false+).
      def follow_engines(value = true) = @settings.follow_engines = value

      # Treats private and loopback addresses as public (or not with +false+).
      def allow_private_hosts(value = true) = @settings.allow_private_hosts = value

      # Sets what gets a reply to a post: +handler+ (anything that answers
      # +call+) or the block, called with a WarpEngine::Feeds::ActivityPub::Reply.
      #
      #   on_reply { |reply| Feedback.deliver(reply) }
      def on_reply(handler = nil, &block)
        callable = handler || block #: (Object & Feeds::ActivityPub::_ReplyHandler)?
        @settings.on_reply = callable
      end
    end
  end
end
