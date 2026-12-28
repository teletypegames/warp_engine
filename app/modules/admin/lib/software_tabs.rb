module WarpEngine
  module Admin
    # The tabs of a software's admin page, each on its own member route
    # (<tt>/admin/softwares/:id/KEY</tt>, Details on the page itself): Details,
    # Images, Links, Releases, one tab a host's additional resource
    # (WarpEngine::Feeds::AdditionalResource, e.g. SEO) and Feed metadata when a
    # feed has something to set per software.
    #
    #   WarpEngine::Admin::SoftwareTabs.all(software).map(&:label)
    #   # => ["Details", "Images (2)", "Links (1)", "Releases (3)", "SEO", "Feed metadata"]
    module SoftwareTabs
      # One tab: its +key+ (the member action, +show+ for Details) and +label+.
      class Tab < ::Data.define(:key, :label); end

      # The keys of the tabs every software page has besides Details.
      FIXED = %w[images links releases].freeze

      # The key of the Feed metadata tab.
      FEEDS = "feeds".freeze

      # The key of the Directories section of the Feed metadata tab.
      DIRECTORIES = "directories".freeze

      module_function

      # Returns the additional resources of the softwares, each with a tab.
      def additional_resources = Feeds::AdditionalResource.for(:software)

      # Returns the additional resource whose tab is +key+, or +nil+.
      def additional_resource(key) = additional_resources.find { |extra| extra.association.to_s == key.to_s }

      # Returns the keys of the member actions that show a tab: FIXED, the
      # additional resources' and FEEDS.
      def member_keys = FIXED + additional_resources.map { |extra| extra.association.to_s } + [ FEEDS ]

      # Returns +true+ when +key+ names a tab other than Details.
      def member?(key) = member_keys.include?(key.to_s)

      # Returns +true+ when the Feed metadata tab has something to show: a feed
      # with a metadata schema, a publishing feed or a directory.
      def feeds? = feeds.any? || directories.any?

      # Returns the feeds on the Feed metadata tab: the publishing ones and
      # the ones with a metadata schema, each once.
      def feeds = (Feeds.publishing + Feeds.with_metadata).uniq(&:key)

      # Returns the directory feeds (WarpEngine::Feeds::Directory) that take
      # titles of +platform+, or of any platform without one.
      def directories(platform = nil)
        Feeds.all.select { |feed| feed.is_a?(Feeds::Directory) && (platform.nil? || feed.platform == platform.to_s) } #: Array[Feeds::Directory]
      rescue ConfigurationError
        []
      end

      # Returns the sections of +software+'s Feed metadata tab as a Tab list,
      # each on its own address (<tt>/admin/softwares/:id/feeds?feed=KEY</tt>):
      # Directories when a directory takes the software's platform, then one
      # a feed (#feeds), named by its key.
      def feed_sections(software)
        sections = [] #: Array[Tab]
        sections << Tab.new(key: DIRECTORIES, label: WarpEngine::Admin.t("tabs.directories")) if directories(software.platform).any?
        sections + feeds.map { |feed| Tab.new(key: feed.key, label: feed.key) }
      end

      # Returns the Tab list of +software+'s page, in order.
      def all(software)
        tabs = [
          Tab.new(key: "show", label: WarpEngine::Admin.t("common.details")),
          Tab.new(key: "images", label: WarpEngine::Admin.t("tabs.images", count: software.software_images.size)),
          Tab.new(key: "links", label: WarpEngine::Admin.t("tabs.links", count: software.links.size)),
          Tab.new(key: "releases", label: WarpEngine::Admin.t("tabs.releases", count: software.releases.size))
        ]
        tabs += additional_resources.map { |extra| Tab.new(key: extra.association.to_s, label: extra.label) }
        tabs << Tab.new(key: FEEDS, label: WarpEngine::Admin.t("tabs.feeds")) if feeds?
        tabs
      end
    end
  end
end
