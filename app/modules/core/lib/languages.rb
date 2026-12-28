module WarpEngine
  # The languages of the catalog's words (WarpEngine::Configuration#locales).
  # They are the catalog's, not the request's: what reads them asks for one by
  # its code, never through <tt>I18n.locale</tt>.
  #
  #   WarpEngine::Languages.default          # => "en"
  #   WarpEngine::Languages.resolve("hu-HU") # => "hu"
  module Languages
    # The form of a language code: <tt>en</tt>, <tt>pt-br</tt>.
    FORMAT = /\A[a-z]{2,3}(-[a-z0-9]{2,8})?\z/

    # The languages the engine's own words (the builtin tags, the admin) come in.
    SHIPPED = %w[en hu].freeze

    module_function

    # Returns the codes of the catalog's languages, the default first.
    def available = WarpEngine.config.locales

    # Returns the code of the default language, the first of #available.
    def default = available.first.to_s

    # Returns the language of #available that +value+ (a code, a regional one
    # included) asks for, or #default.
    def resolve(value)
      code = value.to_s.strip.downcase.tr("_", "-")
      [ code, code.split("-").first ].find { |candidate| available.include?(candidate) } || default
    end

    # Returns +values+ as a frozen list of language codes, each once. Raises
    # ArgumentError for an empty list or a malformed code.
    def checked(values)
      codes = values.flatten.map { |value| value.to_s.downcase.tr("_", "-") }.uniq
      raise ArgumentError, "locales needs at least one language" if codes.empty?

      wrong = codes.reject { |code| code.match?(FORMAT) }
      raise ArgumentError, "locales: #{wrong.join(', ')} is not a language code" if wrong.any?

      codes.freeze
    end
  end
end
