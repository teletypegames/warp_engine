module WarpEngine
  module Catalog
    # The rule every public feed (WarpEngine::Feeds::Base#public?) holds and no
    # setting turns off: a development build never goes out, and neither does
    # a software that is removed, that the tag rule keeps out (the +public+
    # audience's, WarpEngine::Catalog::Audiences, or a feed's own), that the
    # access policy hides from an anonymous caller or that it gates. The
    # trusted sync feed is not under it; its own filters decide.
    #
    #   WarpEngine::Catalog::PublicRule.new.reason(release) # => nil or "the dev channel never goes out"
    class PublicRule
      # [rule] the WarpEngine::Catalog::TagRule softwares must pass; +nil+ for
      #        the +public+ audience's in force (read once, on first use)
      def initialize(rule: nil)
        @rule = rule
      end

      # Returns the WarpEngine::Catalog::TagRule the rule applies.
      def tag_rule
        @tag_rule ||= @rule || Audiences.rule(:public)
      end

      # Returns why +release+ may not go out on a public feed, as a sentence,
      # or +nil+ when it may.
      def reason(release)
        return "the release is removed" if release.deleted_at
        return "the dev channel never goes out" if release.dev?

        software_reason(release.software)
      end

      # Returns why +software+ may not appear on a public feed, as a
      # sentence, or +nil+ when it may.
      def software_reason(software)
        return "the release has no software" if software.nil?
        return "the software is removed" if software.deleted_at

        refused = tag_rule.reason(software)
        return "the audience rule keeps it out (#{refused})" if refused
        return "the access policy hides it" unless visible?(software)

        "it is gated" if WarpEngine.access_policy.access_for(software: software, subject: nil).gated
      end

      # Returns +true+ when +release+ passes (#reason is +nil+).
      def admits?(release) = reason(release).nil?

      private

      def visible?(software) = WarpEngine.access_policy.visible_software_scope(subject: nil).exists?(id: software.id)
    end
  end
end
