module WarpEngine
  module Catalog
    # The named tags of the catalog: the host declares them in its
    # configuration (WarpEngine::Configuration#tag), each with a closed list of
    # values, and a WarpEngine::Catalog::Software carries at most one value of
    # each (WarpEngine::Catalog::SoftwareTagging). The order is the order of the
    # declaration. The engine declares the BUILTIN tags +status+ and +category+
    # itself (WarpEngine::Configuration#initialize); a host replaces them with a
    # +tag+ of the same key or takes them away (+remove_tag+). Nothing may
    # count on them: a catalog may have neither.
    #
    #   WarpEngine.configure do
    #     tag :origin, label: "Origin" do
    #       value :original,   label: "Original idea", badge_label: "Original", abbr: "ORIG"
    #       value :adaptation, label: "Adaptation",    badge_label: "Adaptation", abbr: "ADPT"
    #     end
    #   end
    #
    #   WarpEngine::Catalog::Tags.find(:origin).value(:original).badge_label # => "Original"
    #
    # A text is a String or, in a catalog with more languages
    # (WarpEngine::Configuration#locales), a Hash of language to text:
    # <tt>label: { en: "Origin", hu: "Eredet" }</tt>.
    module Tags
      # Allowed characters of a tag or value key: lower-case letters, digits and underscore.
      KEY_FORMAT = /\A[a-z0-9_]+\z/

      # The longest tag or value key.
      KEY_LENGTH = 32

      # The longest badge label.
      BADGE_LABEL_LENGTH = 14

      # The longest abbreviation.
      ABBR_LENGTH = 4

      # The filter value that matches the softwares without a value of the tag.
      NONE = "none".freeze

      # The key of the builtin status tag: required, every software has one.
      STATUS = "status".freeze

      # The key of the builtin category tag.
      CATEGORY = "category".freeze

      # The tags the engine declares itself; a host may replace or remove them.
      BUILTIN = [ STATUS, CATEGORY ].freeze

      # One value of a tag: its +key+, the full +labels+, the short +badge_labels+
      # (one word or a hyphenated word, the text of a badge; both a
      # WarpEngine::LocalizedText, read with #label and #badge_label), the +abbr+
      # (at most ABBR_LENGTH printable ASCII characters, for 40-column and text
      # screens, the same in every language), a +badge+ style hint (or +nil+)
      # and its +position+ in the tag.
      class Value < ::Data.define(:key, :labels, :badge_labels, :abbr, :badge, :position)
        # Returns the full name in +language+, the default language without one.
        def label(language = nil) = labels.in(language)

        # Returns the badge text in +language+, the default language without one.
        def badge_label(language = nil) = badge_labels.in(language)
      end

      # One tag: its +key+, +labels+ and +descriptions+ (a
      # WarpEngine::LocalizedText each, the latter or +nil+; read with #label
      # and #description), +position+,
      # +values+ (a list of Value), whether it is +required+ (a software cannot
      # be saved without a value), its +default+ value key (set on a new
      # software that names none), or +nil+, and whether it is +internal+ (not
      # served to the public: see #own).
      class Tag < ::Data.define(:key, :labels, :descriptions, :position, :values, :required, :default, :internal)
        # Returns the name in +language+, the default language without one.
        def label(language = nil) = labels.in(language)

        # Returns the description in +language+ (the default language without
        # one), or +nil+ when the tag has none.
        def description(language = nil) = descriptions&.in(language)

        # Returns the Value with the key +key+, or +nil+.
        def value(key) = values.find { |value| value.key == key.to_s }

        # Whether +key+ is one of the values.
        def value?(key) = !value(key).nil?

        # Returns the value keys in order.
        def value_keys = values.map(&:key)

        # Whether the engine declares this tag itself (BUILTIN).
        def builtin? = BUILTIN.include?(key)
      end

      # The block of WarpEngine::Configuration#tag: collects the values of one tag.
      class Builder
        # The values declared so far, a list of Value.
        attr_reader :values

        # Creates a builder for the tag +tag_key+ with no values, its texts in
        # +languages+ (language codes, the default first).
        def initialize(tag_key, languages)
          @tag_key = tag_key
          @languages = languages
          @values = []
        end

        # Adds the value +key+ of the tag.
        #
        # [label]       the full name, a String or a Hash of language to text
        # [badge_label] the badge text, the same way (default: +label+); at most BADGE_LABEL_LENGTH characters in every language
        # [abbr]        the abbreviation (default: the first ABBR_LENGTH letters of the key, upper-cased)
        # [badge]       a style hint for clients, or +nil+
        #
        # Raises ArgumentError for a malformed or repeated key or a text too long.
        def value(key, label:, badge_label: nil, abbr: nil, badge: nil)
          key = Tags.checked_key(key, "value of #{@tag_key}")
          raise ArgumentError, "#{@tag_key} has the value #{key} twice" if @values.any? { |value| value.key == key }

          labels = LocalizedText.build(label, "the label of #{@tag_key}:#{key}", @languages) || LocalizedText.new(texts: { @languages.first.to_s => key })
          badge_labels = LocalizedText.build(badge_label, "the badge label of #{@tag_key}:#{key}", @languages) || labels
          raise ArgumentError, "the badge label of #{@tag_key}:#{key} is longer than #{BADGE_LABEL_LENGTH}" if badge_labels.texts.each_value.any? { |text| text.length > BADGE_LABEL_LENGTH }

          abbr = (abbr || key.delete("_")[0, ABBR_LENGTH]).to_s.upcase
          raise ArgumentError, "the abbr of #{@tag_key}:#{key} must be 1-#{ABBR_LENGTH} printable ASCII characters" unless abbr.match?(/\A[\x21-\x7E]{1,#{ABBR_LENGTH}}\z/o)

          @values << Value.new(key: key, labels: labels, badge_labels: badge_labels, abbr: abbr, badge: badge&.to_s,
                               position: @values.size + 1)
        end
      end

      module_function

      # Returns every Tag in order, the BUILTIN ones first.
      def all = WarpEngine.config.tags.values

      # Returns the tags the host declared beyond the BUILTIN ones, in order:
      # what the +tags+ field of the catalog API, the feeds and the badges carry.
      # An +internal+ tag is not among them (see #internal).
      def own = all.reject { |tag| tag.builtin? || tag.internal }

      # Returns the +internal+ tags: the admin and the feeds' tag rules see
      # them, the public does not.
      def internal = all.select(&:internal)

      # Whether +key+ is a BUILTIN tag.
      def builtin?(key) = BUILTIN.include?(key.to_s)

      # Whether the host declared any tag of its own (#own).
      def any? = own.any?

      # Returns the tag keys in order.
      def keys = WarpEngine.config.tags.keys

      # Returns the Tag with the key +key+, or +nil+.
      def find(key) = WarpEngine.config.tags[key.to_s]

      # Whether +value+ is a value of the tag +tag+.
      def valid?(tag, value) = find(tag)&.value?(value) == true

      # Returns +key+ as a String. Raises ArgumentError when it is not a key
      # (KEY_FORMAT, KEY_LENGTH); +what+ names it in the message.
      def checked_key(key, what)
        key = key.to_s
        raise ArgumentError, "#{what} #{key.inspect} must match #{KEY_FORMAT.source} and be at most #{KEY_LENGTH} long" unless key.match?(KEY_FORMAT) && key.length <= KEY_LENGTH

        key
      end

      # Returns +input+ read as tag assignments: a Hash (or
      # ActionController::Parameters) of tag key to value key, or a String
      # <tt>"origin=adaptation, content=handwritten"</tt> (the Lua header form).
      # Keys and values are stripped Strings; a blank value stays +nil+ (it
      # clears the tag). Returns an empty Hash for +nil+ or anything else.
      def parse(input)
        pairs = case input
        when String then input.split(/[,;]/).map { |pair| pair.split(/[=:]/, 2) }
        else hash_of(input).to_a
        end
        result = {} #: Hash[String, String?]
        pairs.each do |tag, value|
          key = tag.to_s.strip
          result[key] = value.to_s.strip.presence unless key.empty?
        end
        result
      end

      # Returns the pairs of +assignments+ (as #parse reads them) whose tag or
      # value the host did not declare, as <tt>"tag"</tt> or <tt>"tag:value"</tt> Strings.
      def unknown(assignments)
        parse(assignments).filter_map do |tag, value|
          next tag unless find(tag)
          next "#{tag}:#{value}" if value && !valid?(tag, value)
        end
      end

      # Returns +assignments+ (as #parse reads them) without the pairs #unknown names.
      def known(assignments)
        parse(assignments).select { |tag, value| find(tag) && (value.nil? || valid?(tag, value)) }
      end

      # Returns +tags+ (tag key to value key) in the declared order, without
      # the pairs the host does not declare; without the BUILTIN tags unless
      # +builtin+.
      def ordered(tags, builtin: false)
        (builtin ? all : own).filter_map { |tag| [ tag.key, tags[tag.key] ] if tag.value?(tags[tag.key]) }.to_h
      end

      # Returns the name of the ransack scope of WarpEngine::Catalog::Software that
      # filters on the tag +key+ (the admin's filter of that tag): <tt>tagged_KEY</tt>.
      def scope_name(key) = "tagged_#{key}"

      # Returns the Value list of +tags+ (tag key to value key) in the declared
      # order; the BUILTIN tags only when +builtin+.
      def values_of(tags, builtin: false)
        ordered(tags, builtin: builtin).filter_map { |tag, value| find(tag)&.value(value) }
      end

      # Returns the tags that are required (Tag#required), in order.
      def required = all.select(&:required)

      # Returns the abbreviations of +tags+ (tag key to value key) joined by
      # spaces, <tt>"ORIG AI/H"</tt>; empty when none is set.
      def abbrs(tags) = values_of(tags).map(&:abbr).join(" ")

      # Returns the filter of a request parameter: a Hash of tag key to a list
      # of value keys (NONE among them for "no value"), from +input+ (a Hash or
      # ActionController::Parameters of tag key to comma-separated values, or to
      # a list). Unknown tags are dropped; an unknown value matches nothing.
      # The BUILTIN tags filter too (<tt>tag[status]=released</tt>); the
      # internal ones only when +internal+ (the admin's filters).
      def filter(input, internal = false)
        result = {} #: Hash[String, Array[String]]
        hash_of(input).each do |tag, values|
          declared = find(tag)
          next if declared.nil? || (declared.internal && !internal)

          entries = Array(values) #: Array[untyped]
          list = entries.flat_map { |value| value.to_s.split(",") }.map(&:strip).reject(&:empty?)
          result[tag.to_s] = list.uniq if list.any?
        end
        result
      end

      # Returns an object with a reader per declared tag answering its value
      # in +tags+ (tag key to value key), or +nil+: what a form builds its
      # inputs on.
      def form_object(tags)
        return nil if keys.empty?

        Struct.new(*keys.map(&:to_sym)).new(*keys.map { |key| tags[key] })
      end

      # Returns +input+ as a plain Hash with String keys.
      def hash_of(input)
        parameters = input #: ActionController::Parameters
        hash = input.respond_to?(:to_unsafe_h) ? parameters.to_unsafe_h : input
        hash.is_a?(Hash) ? hash.transform_keys(&:to_s) : {}
      end
    end
  end
end
