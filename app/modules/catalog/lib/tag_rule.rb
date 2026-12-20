module WarpEngine
  module Catalog
    # A rule over the named tags (WarpEngine::Catalog::Tags) that lets a
    # software through or not: an +allow+ and a +deny+ list of
    # <tt>tag:value</tt> entries (WarpEngine::Catalog::Tags::NONE as the value
    # stands for "no value of the tag"). Within one tag the +allow+ entries
    # are alternatives, across tags all must hold; one matching +deny+ entry
    # keeps the software out. Empty lists let everything through.
    #
    # The audiences (WarpEngine::Catalog::Audiences), the feeds' own
    # +allowed_tags+/+denied_tags+, the store engines' configs and the sync
    # directions all decide with it.
    #
    #   rule = TagRule.build(allow: %w[status:released status:archived], deny: %w[content:ai_generated])
    #   rule.admits?(software)       # => true or false
    #   rule.apply(SoftwareRepository.kept) # the relation of the softwares it lets through
    class TagRule < ::Data.define(:allow, :deny)
      # Returns a rule from +allow+ and +deny+, each a list of
      # <tt>tag:value</tt> Strings (or Symbols), or one String of them
      # separated by commas or white space. Entries are stripped,
      # down-cased and deduplicated. Raises ArgumentError for an entry that is
      # not <tt>tag:value</tt>.
      def self.build(allow: [], deny: [])
        new(allow: entries(allow), deny: entries(deny))
      end

      # Returns +input+ (as #build takes it) as a sorted, deduplicated list of
      # <tt>tag:value</tt> Strings. Raises ArgumentError for a malformed entry.
      def self.entries(input)
        list = input.is_a?(String) ? input.split(/[\s,]+/) : Array(input)
        list.map { |entry| entry.to_s.strip.downcase }.reject(&:empty?).each do |entry|
          raise ArgumentError, "#{entry.inspect} is not tag:value" unless entry.match?(/\A[a-z0-9_]+:[a-z0-9_-]+\z/)
        end.uniq.freeze
      end

      # Returns +list+ (<tt>tag:value</tt> Strings) grouped by tag: a Hash of
      # tag key to the list of its value keys.
      def self.grouped(list)
        groups = {} #: Hash[String, Array[String]]
        list.each do |entry|
          tag, value = entry.split(":", 2) #: [String, String]
          (groups[tag] ||= []) << value
        end
        groups
      end

      # Whether both lists are empty (the rule lets everything through).
      def empty? = allow.empty? && deny.empty?

      # Returns the +allow+ entries grouped by tag (see ::grouped).
      def allowed = self.class.grouped(allow)

      # Returns the +deny+ entries grouped by tag (see ::grouped).
      def denied = self.class.grouped(deny)

      # Whether the rule lets +software+ (a WarpEngine::Catalog::Software, or
      # anything answering +tags(builtin: true)+, or +tags+ with the builtin
      # tags in it) through.
      def admits?(software) = reason(software).nil?

      # Returns why the rule keeps +software+ (as #admits? takes it) out, as
      # a sentence, or +nil+ when it lets it through.
      def reason(software)
        tags = tags_of(software)
        denied.each do |tag, values|
          value = tags[tag].presence || Tags::NONE
          return "#{tag}:#{value} is denied" if values.include?(value)
        end
        allowed.each do |tag, values|
          value = tags[tag].presence || Tags::NONE
          return "#{tag}:#{value} is not allowed" unless values.include?(value)
        end
        nil
      end

      # Whether the rule lets a software with the value +value+ of the tag
      # +tag+ through, judging that tag alone (the vocabulary's
      # +defaultVisible+ of a status).
      def admits_value?(tag, value)
        value = value.to_s.presence || Tags::NONE
        return false if denied.fetch(tag.to_s, []).include?(value)

        allowed_values = allowed[tag.to_s]
        allowed_values.nil? || allowed_values.include?(value)
      end

      # Returns +relation+ (of WarpEngine::Catalog::Software) narrowed to the
      # softwares the rule lets through.
      def apply(relation) = relation.with_tags(allowed).without_tags(denied)

      # Returns the entries naming a tag or value the host does not declare
      # (WarpEngine::Catalog::Tags), the problems worth a validation error.
      def unknown
        (allow + deny).reject do |entry|
          tag, value = entry.split(":", 2)
          value == Tags::NONE ? Tags.find(tag) : Tags.valid?(tag, value)
        end
      end

      # Returns the rule as a Hash, <tt>{ allow: [...], deny: [...] }</tt>.
      def to_h = { allow: allow, deny: deny }

      private

      def tags_of(software)
        record = software #: Software
        software.respond_to?(:taggings) ? record.tags(builtin: true) : software.tags.to_h.transform_keys(&:to_s)
      end
    end
  end
end
