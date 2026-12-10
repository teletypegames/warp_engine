module WarpEngine
  module Feeds
    class ActivityPub
      # steep:ignore:start

      # A fediverse reply to a post of a software, as the host's
      # Configuration#on_reply gets it: the +software+ (its name), the +title+
      # of the software, the +note_url+ of the post it answers, the reply's own
      # +url+, its +author+ (<tt>user@host</tt>, or the actor's address when the
      # handle is unknown) and +author_url+, its +text+ (plain, at most
      # TEXT_LENGTH characters) and when it was +published_at+ (a Time, or
      # +nil+).
      Reply = ::Data.define(:software, :title, :note_url, :url, :author, :author_url, :text, :published_at) do
        # How long +text+ may be.
        const_set(:TEXT_LENGTH, 2000)

        # Returns the plain text of the HTML +html+ of a post: paragraphs and
        # line breaks kept as new lines, tags dropped, entities decoded, cut to
        # TEXT_LENGTH.
        def self.plain_text(html)
          text = html.to_s.gsub(%r{<br\s*/?>}i, "\n").gsub(%r{</p>\s*}i, "\n\n")
          text = Loofah.fragment(text).text(encode_special_chars: false)
          text.gsub(/[ \t]+\n/, "\n").gsub(/\n{3,}/, "\n\n").strip.truncate(self::TEXT_LENGTH)
        end

        # Returns the reply as a Hash with string keys, +published_at+ as an
        # ISO 8601 string: what a job carries.
        def to_job = to_h.transform_keys(&:to_s).merge("published_at" => published_at&.iso8601)

        # Returns the Reply of the Hash +hash+ that #to_job made.
        def self.from_job(hash)
          values = hash.to_h.transform_keys(&:to_sym)
          new(**values, published_at: values[:published_at].presence && Time.iso8601(values[:published_at]))
        end
      end
      # steep:ignore:end
    end
  end
end
