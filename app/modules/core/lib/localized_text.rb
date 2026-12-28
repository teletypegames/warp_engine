module WarpEngine
  # A short text of the configuration in one or more languages: the label of a
  # tag. The host writes it as a String (the default language's) or as a Hash of
  # language code to text; a language without a text reads the default's.
  #
  #   text = WarpEngine::LocalizedText.build({ en: "Origin", hu: "Eredet" }, "the label", %w[en hu])
  #   text.in("hu") # => "Eredet"
  #   text.in("de") # => "Origin"
  class LocalizedText < ::Data.define(:texts)
    # Returns the LocalizedText of +input+ (a String or a Hash of language to
    # text), or +nil+ without a text. +what+ names it in the message.
    # Raises ArgumentError for a language not in +languages+.
    def self.build(input, what, languages)
      pairs = input.is_a?(Hash) ? input.transform_keys(&:to_s) : { languages.first.to_s => input.to_s }
      unknown = pairs.keys - languages
      raise ArgumentError, "#{what} is given in #{unknown.join(', ')}, not a language of the catalog (locales #{languages.join(', ')})" if unknown.any?

      given = pairs.reject { |_, text| text.strip.empty? }
      given.empty? ? nil : new(texts: given.freeze)
    end

    # Returns the text in +language+ (a code), else in the default language
    # (WarpEngine::Languages.default), else the first one given.
    def in(language = nil)
      texts[language.to_s] || texts[Languages.default] || texts.values.first.to_s
    end
  end
end
