module WarpEngine
  module Feeds
    class Sync
      # Decides whether a release passes a sync direction, and which of its
      # files, from the direction's settings (WarpEngine::Feeds::Sync::Outbound or
      # WarpEngine::Feeds::Sync::Inbound). In order: the channel,
      # the software switch, the +denied_*+ lists (softwares, platforms, named
      # tags), then the +allowed_*+ lists (software name, platform, named
      # tags): every list given must match. The tag lists are a
      # WarpEngine::Catalog::TagRule over every tag the catalog has, +status+
      # and +category+ among them (<tt>status:released</tt>, <tt>category:game</tt>).
      # A filter #for a WarpEngine::Feeds::Sync::Peer also holds back the channels the
      # peer leaves out of its own +allowed_channels+.
      class Filter
        # [config] the direction's settings, by default WarpEngine::Feeds::Sync.config.outbound
        # [peer]   the WarpEngine::Feeds::Sync::Peer whose channels narrow it, or +nil+
        def initialize(config = Sync.config.outbound, peer: nil)
          @config = config
          @peer = peer
        end

        # Returns a filter with the same settings, narrowed to the channels of
        # +peer+ (a WarpEngine::Feeds::Sync::Peer, or +nil+ for none).
        def for(peer) = self.class.new(@config, peer: peer)

        # Returns why +release+ does not pass, as a sentence, or +nil+ when it
        # does. Does not look at whether the direction is enabled.
        def reason(release) = reason_for(release.software, release.version)

        # Returns why the +version+ of +software+ (a
        # WarpEngine::Catalog::Software, or anything answering +name+,
        # +platform+ and +tags+ with the builtin tags in it) does not pass, or +nil+.
        def reason_for(software, version)
          return "the release has no software" if software.nil?

          channel = Catalog::ReleaseChannel.of(version)
          return "the #{channel} channel is not in allowed_channels" unless list(:allowed_channels).include?(channel)
          peer = @peer
          return "the #{channel} channel is not in #{peer.label}'s channels" if peer && peer_refuses?(peer, channel)

          switch_reason(software) || denied_reason(software) || allowed_reason(software)
        end

        # Returns +true+ when #reason has nothing against +release+.
        def allowed?(release) = reason(release).nil?

        # Returns the WarpEngine::Platform::KindSpec list of +platform+ whose
        # files go: the required ones and those the kind lists allow.
        def kind_specs(platform)
          platform.kind_specs.select { |spec| spec.required || self.class.kind_allowed?(spec.name, @config) }
        end

        # Returns +true+ when the kind lists of +config+ let the files of +kind+ go.
        def self.kind_allowed?(kind, config)
          kind = AssetKinds.canonical(kind)
          allowed = AssetKinds.canonical_list(config.try(:allowed_kinds))
          return false if AssetKinds.canonical_list(config.try(:denied_kinds)).include?(kind)

          allowed.empty? || allowed.include?(kind)
        end

        # Returns +true+ when +name+ matches one of +patterns+, strings in which
        # <tt>*</tt> stands for any text; the match is case-insensitive and whole.
        def self.name_matches?(name, patterns)
          Array(patterns).any? do |pattern|
            Regexp.new("\\A#{Regexp.escape(pattern.to_s).gsub('\*', '.*')}\\z", Regexp::IGNORECASE).match?(name.to_s)
          end
        end

        private

        def list(name)
          values = Array(@config.public_send(name)) #: Array[_ToS]
          values.map(&:to_s)
        end

        def peer_refuses?(peer, channel)
          channels = peer.channels
          channels.any? && !channels.include?(channel)
        end

        def switch_reason(software)
          case @config.software_switch
          when :opt_out then "switched off on the software" if software.try(:sync_enabled) == false
          when :opt_in  then "not switched on on the software" unless software.try(:sync_enabled) == true
          end
        end

        def denied_reason(software)
          return "#{software.name} is in denied_softwares" if self.class.name_matches?(software.name, list(:denied_softwares))
          return "#{software.platform} is in denied_platforms" if list(:denied_platforms).include?(software.platform.to_s)

          refused = Catalog::TagRule.build(deny: list(:denied_tags)).reason(software)
          refused ? "#{refused} by denied_tags" : nil
        end

        def allowed_reason(software)
          names = list(:allowed_softwares)
          return "#{software.name} is not in allowed_softwares" if names.any? && !self.class.name_matches?(software.name, names)

          platforms = list(:allowed_platforms)
          return "#{software.platform.presence || 'no value'} is not in allowed_platforms" if platforms.any? && !platforms.include?(software.platform.to_s)

          refused = Catalog::TagRule.build(allow: list(:allowed_tags)).reason(software)
          refused ? "#{refused} by allowed_tags" : nil
        end
      end
    end
  end
end
