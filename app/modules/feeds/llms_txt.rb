module WarpEngine
  module Feeds
    # The catalog for AI agents, in the llms.txt format (https://llmstxt.org):
    # one Markdown document at <tt>/llms.txt</tt> that names this deployment
    # and links its machine-readable ways in (the catalog API, the feeds, the
    # Admin API, the build platforms), and one at <tt>/llms-full.txt</tt> that
    # adds every title the public rule lets out. Nothing in it calls a model.
    #
    #   feed :llms, type: :llms_txt, title: "Acme Games", summary: "Retro games, free and open source.",
    #               software_url: "https://acme.example/games/%{name}",
    #               sections: [ { title: "Games", links: [ { title: "Catalog", url: "https://acme.example/games",
    #                                                         description: "every game" } ] } ]
    #
    # Options:
    #
    # [title]        the document's title (default: Configuration#store_name, else the host name)
    # [summary]      the one-paragraph summary under the title
    # [details]      paragraphs under the summary, as a String or a list
    # [sections]     the host's own link sections before the engine's: a list of
    #                <tt>{ title:, links: [{ title:, url:, description: }] }</tt>
    # [software_url] the public page of a software, with <tt>%{name}</tt> for
    #                its name (default: Configuration#site_url)
    # [platforms]    the platforms of the titles in <tt>/llms-full.txt</tt>; empty for all
    # [allowed_tags] <tt>tag:value</tt> entries a software must match (WarpEngine::Catalog::TagRule);
    #                with +denied_tags+ it replaces the +public+ audience's rule
    # [denied_tags]  <tt>tag:value</tt> entries that keep a software out
    # [hosts]        the host names it answers; empty for any (+host+ takes one)
    #
    # Endpoints (GET, at the root of the engine's mount):
    #
    # [<tt>/llms.txt</tt>]       the index
    # [<tt>/llms-full.txt</tt>]  the index and the catalog
    #
    # Of several +llms_txt+ feeds the first that answers the request's host
    # answers (LlmsTxt.serving). LlmsTxt::Builder writes the documents.
    class LlmsTxt < Base
      include Dynamic

      # The options an llms_txt feed takes.
      OPTIONS = %i[title summary details sections software_url platforms allowed_tags denied_tags hosts host].freeze

      # The keys a link of a section takes.
      LINK_KEYS = %i[title url description].freeze

      class << self
        # Returns +llms_txt+.
        def type_name = "llms_txt"

        # Draws <tt>/llms.txt</tt> and <tt>/llms-full.txt</tt> into the
        # engine's routes (+mapper+), behind a constraint that lets a request
        # through only when an llms_txt feed answers it (LlmsTxt.serving).
        def draw_routes(mapper)
          mapper.constraints(->(request) { serving(request).present? }) do
            mapper.get "llms.txt", to: "feeds/llms_txt/documents#index", format: false, as: :llms_txt
            mapper.get "llms-full.txt", to: "feeds/llms_txt/documents#full", format: false, as: :llms_full_txt
          end
        end

        # Returns the first llms_txt feed that answers +request+, or +nil+.
        def serving(request)
          Feeds.serving(type_name, request) #: LlmsTxt?
        end
      end

      # Returns the platforms of the titles in <tt>/llms-full.txt</tt>; empty for all.
      def platforms = option_list(:platforms)

      # Returns the title of the documents: the +title+ option, else
      # Configuration#store_name, else the host name of Configuration#site_url,
      # else <tt>"WarpEngine"</tt>.
      def title
        options[:title].presence || WarpEngine.config.store_name.presence ||
          URI(WarpEngine.config.site_url.to_s).host.presence || "WarpEngine"
      rescue URI::InvalidURIError
        "WarpEngine"
      end

      # Returns the summary under the title, or +nil+.
      def summary = options[:summary].presence&.to_s&.squish

      # Returns the paragraphs under the summary.
      def details
        paragraphs = options[:details] #: Object
        Array(paragraphs).map { |paragraph| paragraph.to_s.strip }.reject(&:empty?)
      end

      # Returns the host's sections: a list of Hashes with +title+ and
      # +links+, each link a Hash with +title+, +url+ and +description+.
      def sections
        list = options[:sections] #: Array[untyped]?
        Array(list).map do |entry|
          section = entry.to_h.symbolize_keys
          links = section[:links] #: Array[untyped]?
          { title: section[:title].to_s,
            links: Array(links).map { |link| link.to_h.symbolize_keys.slice(*LINK_KEYS).transform_values(&:to_s) } }
        end
      end

      # Returns the public page of the software +name+: the +software_url+
      # option with the name in it, else Configuration#site_url, else +nil+.
      def software_page(name)
        template = options[:software_url].presence
        return WarpEngine.config.site_url.presence if template.nil?

        format(template.to_s, name: ERB::Util.url_encode(name.to_s))
      end

      # Checks the option keys, the tag rule, the platforms and the sections.
      # Raises ConfigurationError when one is invalid; returns +self+.
      def validate!
        check_keys!(OPTIONS)
        check_tag_rule!
        check_platforms!(platforms)
        sections.each do |section|
          raise ConfigurationError, "#{key}: a section needs a title" if section[:title].empty?

          section[:links].each do |link|
            raise ConfigurationError, "#{key}: a link of #{section[:title]} needs a title and a url" if link[:title].blank? || link[:url].blank?
          end
        end
        self
      rescue ArgumentError, TypeError, KeyError, NoMethodError => e
        raise ConfigurationError, "#{key}: #{e.message}"
      end

      # Returns the Base#descriptor with the +hosts+ and the +documents+: the
      # paths of the two documents.
      def descriptor = super.merge(hosts: hosts, documents: { index: "/llms.txt", full: "/llms-full.txt" })

      # Returns the LlmsTxt::Builder of the feed for the engine mounted at
      # +base_url+.
      def builder(base_url:) = Builder.new(self, base_url: base_url)
    end
  end
end
