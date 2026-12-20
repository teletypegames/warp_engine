require "erb"

module WarpEngine
  module Feeds
    class ActivityPub
      # Renders the text of a post from Configuration#note_template: plain
      # text, one paragraph a line, with placeholders:
      #
      # [<tt>%{title}</tt>, <tt>%{version}</tt>, <tt>%{platform}</tt>] the software, the version, the platform's label
      # [<tt>%{beta}</tt>]     a line saying it is a pre-release, empty on +stable+
      # [<tt>%{summary}</tt>]  the release notes, else the software's description, cut to SUMMARY_LENGTH
      # [<tt>%{notes}</tt>, <tt>%{desc}</tt>] the two in full
      # [<tt>%{url}</tt>]      the public page of the software
      # [<tt>%{play_url}</tt>] where it plays in the browser
      # [<tt>%{hashtags}</tt>] the hashtags, <tt>#name</tt> each
      #
      # A line whose placeholder is empty is left out. The text is escaped;
      # addresses and hashtags become links.
      module Content
        # How long %{summary} may be.
        SUMMARY_LENGTH = 300

        # The line of %{beta}.
        BETA_LINE = "This is a pre-release.".freeze

        # A placeholder in the template.
        PLACEHOLDER = /%\{(\w+)\}/

        # An address in the text.
        URL = %r{https?://[^\s<]+}

        module_function

        # Returns the HTML of a post: +template+ with +values+ (a Hash of
        # placeholder name to text), one <tt><p></tt> a line. +tags+ (Hash of
        # hashtag name to its address) turns the hashtags into links.
        def render(template, values, tags: {})
          lines = template.to_s.lines.map(&:strip).reject(&:empty?)
          paragraphs = lines.filter_map do |line|
            names = line.scan(PLACEHOLDER).flatten
            next nil if names.any? { |name| values[name.to_sym].to_s.strip.empty? }

            text = line.gsub(PLACEHOLDER) do
              name = Regexp.last_match(1) #: String
              values[name.to_sym].to_s.strip
            end
            "<p>#{linkify(text, tags)}</p>"
          end
          paragraphs.join
        end

        # Returns +text+ escaped, with every address and every hashtag of +tags+ as a link.
        def linkify(text, tags)
          parts = text.split(/(#{URL})/o)
          parts.map.with_index do |part, index|
            next %(<a href="#{ERB::Util.html_escape(part)}" rel="nofollow noopener" target="_blank">#{ERB::Util.html_escape(part)}</a>) if index.odd?

            ERB::Util.html_escape(part).gsub(/#(\w+)/) do
              word = Regexp.last_match(1) #: String
              href = tags[word.downcase]
              href ? %(<a href="#{ERB::Util.html_escape(href)}" class="mention hashtag" rel="tag">#<span>#{word}</span></a>) : "##{word}"
            end
          end.join
        end

        # Returns +text+ cut to +length+ characters on a word boundary, with an ellipsis when cut.
        def summary(text, length = SUMMARY_LENGTH)
          flat = text.to_s.gsub(/\s+/, " ").strip
          return flat unless flat.length > length

          head = flat[0, length - 1] #: String
          "#{head.sub(/\s+\S*\z/, '')}…"
        end

        # Returns +name+ as a hashtag word: letters and digits only, or +nil+ when none is left.
        def hashtag(name)
          word = name.to_s.gsub(/[^\p{Alnum}]/, "")
          word.empty? ? nil : word
        end
      end
    end
  end
end
