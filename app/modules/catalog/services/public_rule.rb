module WarpEngine
  module Catalog
    # The rule every public feed (WarpEngine::Feeds::Base#public?) holds and no
    # setting turns off: a development build never goes out, and neither does
    # a software that is removed, whose status the clients do not list by
    # default (WarpEngine::Catalog::SoftwareStatus.default_visible_keys), that the
    # access policy hides from an anonymous caller or that it gates. The
    # trusted sync feed is not under it; its own filters decide.
    #
    #   WarpEngine::Catalog::PublicRule.new.reason(release) # => nil or "the dev channel never goes out"
    class PublicRule
      # Returns why +release+ may not go out on a public feed, as a sentence,
      # or +nil+ when it may. +listed+ is the list of statuses that may go
      # out, by default the ones the clients list by default; a directory
      # that names its own statuses passes those.
      def reason(release, listed: nil)
        return "the release is removed" if release.deleted_at
        return "the dev channel never goes out" if release.dev?

        software_reason(release.software, listed: listed)
      end

      # Returns why +software+ may not appear on a public feed, as a
      # sentence, or +nil+ when it may; +listed+ as in #reason.
      def software_reason(software, listed: nil)
        listed ||= WarpEngine::Catalog::SoftwareStatus.default_visible_keys
        return "the release has no software" if software.nil?
        return "the software is removed" if software.deleted_at
        return "the #{software.status} status is not listed" unless listed.include?(software.status)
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
