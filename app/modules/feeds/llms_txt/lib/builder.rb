module WarpEngine
  module Feeds
    class LlmsTxt
      # Writes the two Markdown documents of an llms_txt feed
      # (WarpEngine::Feeds::LlmsTxt): the title, the summary, the host's
      # sections, then the engine's own ways in read from the configuration
      # and the feed descriptors; the full document adds the titles the
      # public rule lets out, by name, each with its newest stable or beta
      # release.
      #
      #   LlmsTxt::Builder.new(feed, base_url: "https://acme.example").index
      class Builder
        # The release channels a title's newest release is picked from.
        CHANNELS = [ Catalog::ReleaseChannel::STABLE, Catalog::ReleaseChannel::BETA ].freeze

        # The feed the documents are of.
        attr_reader :feed

        # A builder for +feed+ (a WarpEngine::Feeds::LlmsTxt) of the engine
        # mounted at +base_url+ (scheme, host and mount path, no trailing slash).
        def initialize(feed, base_url:)
          @feed = feed
          @base = base_url.to_s.chomp("/")
          @rule = Catalog::PublicRule.new(rule: feed.tag_rule)
        end

        # Returns <tt>/llms.txt</tt> as a String.
        def index = document(full: false)

        # Returns <tt>/llms-full.txt</tt> as a String: the index and the catalog.
        def full = document(full: true)

        private

        def document(full:)
          blocks = [ head ] #: Array[String?]
          feed.sections.each { |section| blocks << section_block(section[:title], section[:links]) }
          blocks << section_block("Catalog API", catalog_links)
          blocks << section_block("Feeds", feed_links)
          blocks << section_block("Admin API", admin_links)
          blocks << section_block("Build and publish", build_links)
          blocks << (full ? catalog_block : section_block("Optional", full_link))
          "#{blocks.compact.join("\n\n")}\n"
        end

        def head
          lines = [ "# #{feed.title}" ]
          lines << "> #{feed.summary}" if feed.summary
          lines.concat(feed.details)
          lines << "This is a WarpEngine #{VERSION} catalog (catalog API version #{API_VERSION}): " \
                   "every way in below is plain HTTP and JSON, and none needs a sign-in unless it says so."
          lines.join("\n\n")
        end

        def section_block(title, links)
          return nil if links.empty?

          "## #{title}\n\n" + links.map { |link| link_line(link) }.join("\n")
        end

        def link_line(link)
          line = "- [#{link[:title]}](#{link[:url]})"
          link[:description].present? ? "#{line}: #{link[:description]}" : line
        end

        def url(path) = "#{@base}#{path}"

        def catalog_links
          config = WarpEngine.config
          links = [
            { title: "Service descriptor", url: url("/api/service"),
              description: "what this deployment offers: engine and API version, paging, sign-in, the Admin API and every feed; read it first" },
            { title: "Catalog", url: url("/api/software"),
              description: "every title as JSON with its releases and asset paths, #{config.catalog_page_size.to_i} a page " \
                           "(at most #{config.catalog_max_page_size.to_i}); filter with q, platform, category, status and tag" },
            { title: "Facets", url: url("/api/software/facets"), description: "the counts behind the catalog's filters" },
            { title: "Vocabulary", url: url("/api/software/vocabulary"),
              description: "the platforms, categories, statuses and tags the filters take, with their labels" },
            { title: "Highlighted", url: url("/api/software/highlighted"), description: "the titles the catalog features" },
            { title: "Download", url: url("/api/download?path="),
              description: "an asset of a release by the path the catalog gives it, counted as a download" }
          ]
          links << { title: "Stores", url: url("/api/stores"), description: "the store clients that install from this catalog" } if Clients::StoreRegistry.enabled?
          links
        end

        def feed_links
          Feeds.descriptors.flat_map { |descriptor| descriptor_links(descriptor) }
        end

        def descriptor_links(descriptor)
          case descriptor[:type]
          when "directory"
            Array(descriptor[:urls]).map do |address|
              { title: "#{descriptor[:key]} directory", url: address,
                description: "#{platform_words(descriptor)} files in a folder with an #{descriptor[:index]} index" }
            end
          when "rss"
            descriptor[:feeds].to_h.map do |name, path|
              { title: "#{name.to_s.capitalize} (Atom)", url: url(path), description: "the newest #{name} as an Atom feed" }
            end
          when "assembly64"
            Array(descriptor[:hosts]).map do |host|
              { title: "Assembly64 search", url: "https://#{host}#{descriptor[:path]}",
                description: "the #{platform_words(descriptor)} titles for Assembly64 clients" }
            end
          when "activity_pub"
            [ { title: "Fediverse", url: url("/.well-known/webfinger?resource=acct:#{descriptor[:instance].to_s.delete_prefix('@')}"),
                description: "#{descriptor[:instance]} and one actor per title announce the releases over ActivityPub" } ]
          when "forks"
            [ { title: "Forks", url: url("/api/service"),
                description: "titles here may be forked by other WarpEngine catalogs, which announce themselves to #{descriptor[:engineUrl]}" } ]
          else
            []
          end
        end

        def platform_words(descriptor)
          platforms = Array(descriptor[:platforms])
          platforms.empty? ? "all" : platforms.join(", ")
        end

        def admin_links
          config = WarpEngine.config.admin_api
          return [] unless config.enabled?

          base = url(Admin::Api.url_path)
          links = [ { title: "Admin API", url: base, description: "manages the catalog: needs a bearer token of an administrator" },
                    { title: "OpenAPI", url: "#{base}/openapi.json", description: "the Admin API's contract (OpenAPI 3.1)" } ]
          links << { title: "MCP", url: "#{base}/mcp", description: "the same operations as MCP tools (streamable HTTP, the same token)" } if config.mcp?
          links << { title: "API docs", url: absolute(config.public_docs_url), description: "the Admin API documentation" } if config.public_docs_url.present?
          links
        end

        def absolute(address) = address.to_s.start_with?("/") ? url(address) : address.to_s

        def build_links
          [ { title: "Build platforms", url: url("/build/platforms"),
              description: "every platform a release can be built for, with its asset kinds and metadata schema" },
            { title: "Builds", url: url("/api/builds"), description: "which build ran for which title and platform" } ]
        end

        def full_link
          [ { title: "Full catalog", url: url("/llms-full.txt"), description: "this document and every public title in one file" } ]
        end

        def catalog_block
          entries = titles.map { |software| title_block(software) }
          return nil if entries.empty?

          "## Titles\n\n#{entries.join("\n\n")}"
        end

        def titles
          Catalog::SoftwareRepository.by_name_with_releases(platforms: feed.platforms).reject { |software| @rule.software_reason(software) }
        end

        def title_block(software)
          name = software.title.presence || software.name
          page = feed.software_page(software.name)
          release = newest_release(software)
          facts = [ "name `#{software.name}`", "platform #{software.platform}", software.author.presence && "by #{software.author}",
                    software.license.presence && "licence #{software.license}",
                    release && "newest release #{release.version} (#{release.channel}, #{release.created_at&.utc&.to_date})" ].compact
          lines = [ "### #{page ? "[#{name}](#{page})" : name}", facts.join(" · ") ]
          lines << software.desc.to_s.squish if software.desc.present?
          lines << "JSON: #{url("/api/software?q=#{ERB::Util.url_encode(software.name.to_s)}")}"
          lines.join("\n\n")
        end

        def newest_release(software)
          software.releases.select { |release| !release.discarded? && CHANNELS.include?(release.channel) }
                  .max_by { |release| release.created_at || Time.at(0) }
        end
      end
    end
  end
end
