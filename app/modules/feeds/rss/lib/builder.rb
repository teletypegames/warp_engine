require "rexml/document"

module WarpEngine
  module Feeds
    class Rss
      # Writes the Atom documents of an rss feed (WarpEngine::Feeds::Rss):
      # picks the releases or software the public rule lets out and renders
      # them with the <tt>we:</tt> fields. The category of a software is a
      # +category+ element, and every value of its named tags one more, its
      # +term+ the value key, its +label+ the badge label and its +scheme+
      # <tt>tag:KEY</tt>.
      #
      #   Rss::Builder.new(feed).releases(self_url: request.original_url)
      class Builder
        # The feed the documents are of.
        attr_reader :feed

        # A builder for +feed+ (a WarpEngine::Feeds::Rss).
        def initialize(feed)
          @feed = feed
          @rule = Catalog::PublicRule.new(rule: feed.tag_rule)
        end

        # Returns the Atom document (a String) of the newest releases, of
        # the channel +channel+ only when given (one of the feed's channels;
        # another gives an empty feed), on +platform+ only when given, of the
        # software +name+ only when given. +self_url+ is the document's own
        # address, +subtitle+ is added to the title.
        def releases(self_url:, channel: nil, platform: nil, name: nil, subtitle: "Releases")
          channels = channel ? feed.channels & [ channel.to_s ] : feed.channels
          platforms = platform ? [ platform.to_s ] & (feed.platforms.presence || [ platform.to_s ]) : feed.platforms
          none = [] #: Array[Catalog::Release]
          releases = channels.empty? || platforms.empty? && platform ? none : pick_releases(channels, platforms, name)
          document(self_url, subtitle, releases.map { |release| release_entry(release) })
        end

        # Returns the Atom document (a String) of the newest software;
        # +self_url+ as in #releases.
        def software(self_url:)
          softwares = Catalog::SoftwareRepository.newest(platforms: feed.platforms, limit: feed.limit * 3)
                                                 .reject { |software| @rule.software_reason(software) }
                                                 .first(feed.limit)
          document(self_url, "Software", softwares.map { |software| software_entry(software) })
        end

        private

        def pick_releases(channels, platforms, name)
          Catalog::ReleaseRepository.newest(channels: channels, platforms: platforms, name: name, limit: feed.limit * 3)
                                    .reject { |release| @rule.reason(release) }
                                    .first(feed.limit)
        end

        def document(self_url, subtitle, entries)
          doc = REXML::Document.new
          doc << REXML::XMLDecl.new("1.0", "UTF-8")
          root = doc.add_element("feed", "xmlns" => "http://www.w3.org/2005/Atom", "xmlns:we" => NAMESPACE)
          root.add_element("id").text = self_url
          root.add_element("title").text = "#{feed.title} — #{subtitle}"
          root.add_element("updated").text = (entries.map { |entry| entry[:updated] }.max || Time.at(0)).utc.iso8601
          root.add_element("generator", "version" => VERSION).text = "WarpEngine"
          root.add_element("link", "rel" => "self", "type" => "application/atom+xml", "href" => self_url)
          home = WarpEngine.config.site_url.presence
          root.add_element("link", "rel" => "alternate", "type" => "text/html", "href" => home) if home
          entries.each { |entry| add_entry(root, entry) }
          out = +""
          doc.write(output: out)
          out
        end

        def release_entry(release)
          software = release.software
          created = release.created_at #: ActiveSupport::TimeWithZone
          {
            id: "tag:warp-engine,#{created.utc.strftime('%F')}:#{feed.key}/release/#{release.id}",
            title: "#{software.title.presence || software.name} #{release.version}",
            page: feed.software_page(software.name), published: created, updated: release.updated_at || created,
            summary: release.notes.presence || software.desc, author: software.author, category: software.category,
            tags: software.tags,
            we: { kind: "release", software: software.name, version: release.version, channel: release.channel,
                  platform: software.platform }
          }
        end

        def software_entry(software)
          created = software.created_at #: ActiveSupport::TimeWithZone
          {
            id: "tag:warp-engine,#{created.utc.strftime('%F')}:#{feed.key}/software/#{software.id}",
            title: software.title.presence || software.name, page: feed.software_page(software.name),
            published: created, updated: created, summary: software.desc,
            author: software.author, category: software.category, tags: software.tags,
            we: { kind: "software", software: software.name, platform: software.platform }
          }
        end

        def add_entry(root, entry)
          element = root.add_element("entry")
          element.add_element("id").text = entry[:id]
          element.add_element("title").text = entry[:title]
          element.add_element("link", "rel" => "alternate", "type" => "text/html", "href" => entry[:page]) if entry[:page]
          element.add_element("published").text = entry[:published].utc.iso8601
          element.add_element("updated").text = entry[:updated].utc.iso8601
          element.add_element("summary").text = entry[:summary].to_s.truncate(1000) if entry[:summary].present?
          element.add_element("author").add_element("name").text = entry[:author] if entry[:author].present?
          element.add_element("category", "term" => entry[:category]) if entry[:category].present?
          Catalog::Tags.ordered(entry[:tags] || {}).each do |tag, value|
            named = Catalog::Tags.find(tag) #: Catalog::Tags::Tag
            label = named.value(value) #: Catalog::Tags::Value
            element.add_element("category", "term" => value, "scheme" => "tag:#{tag}", "label" => label.badge_label)
          end
          entry[:we].compact.each { |name, value| element.add_element("we:#{name}").text = value.to_s }
        end
      end
    end
  end
end
