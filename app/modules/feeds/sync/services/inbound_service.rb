module WarpEngine
  module Feeds
    class Sync
      # Decides whether a push another engine makes here with its +sync+ token is
      # taken (WarpEngine::Feeds::Sync::Inbound): inbound sync must be on, the token must
      # belong to a WarpEngine::Feeds::Sync::Peer that accepts inbound pushes, the release
      # must pass the inbound lists, and with +protect_local+ a version this
      # engine's CI published is not overwritten. Used by the <tt>/build</tt>
      # endpoints before they upload or publish.
      class InboundService
        # Why a push is refused: the HTTP +status+ to answer and the +message+.
        class Refusal < ::Data.define(:status, :message); end

        # The software a push names, as far as it is known before the publish.
        class Candidate < Struct.new(:name, :platform, :category, :status, :tags, keyword_init: true); end

        # [config] the WarpEngine::Feeds::Sync::Inbound settings, by default WarpEngine::Feeds::Sync.config.inbound
        def initialize(config: Sync.config.inbound)
          @config = config
          @filter = Filter.new(config)
        end

        # Returns the WarpEngine::Feeds::Sync::Peer that owns +token+ (a
        # WarpEngine::Access::ApplicationToken), or +nil+.
        def peer_of(token)
          return nil if token.nil? || token.owner_type != Access::ApplicationToken::SYNC_OWNER_TYPE

          PeerRepository.find_kept_by_id(token.owner_id)
        end

        # Returns a Refusal (403) when an upload of the +version+ of the software
        # +name+ with +token+ is not taken, by the peer or the name, channel and
        # (when the sender names it) platform lists, or +nil+ when it is.
        def refuse_upload(token:, name:, version:, platform: nil)
          refuse_peer(token) || refusal(@filter.reason_for(candidate(name: name, platform: platform.presence), version),
                                        early: true, platform_known: platform.present?)
        end

        # Returns a Refusal when the publish of +input+ (a
        # WarpEngine::Publish::PublishInputDto) with +token+ is not taken: 403 by the peer
        # or the lists (the category from the uploaded metadata, the status of the
        # software here), 409 when +protect_local+ keeps a version the CI
        # published here; +nil+ when it is taken.
        def refuse_publish(token:, input:)
          refused = refuse_peer(token)
          return refused if refused

          software = Catalog::SoftwareRepository.find_kept_by_name(input.name)
          metadata = metadata_of(input)
          refused = refusal(@filter.reason_for(candidate(name: input.name, platform: input.platform,
                                                         category: metadata[:category].presence || software&.category,
                                                         status: software&.status,
                                                         tags: (software&.tags || {}).merge(Catalog::Tags.known(metadata[:tags]).compact)),
                                               input.version))
          refused || protected(software, input.version)
        end

        # Returns a Refusal when a gallery push for +software+ (a
        # WarpEngine::Catalog::Software here, or +nil+) with +token+ is not taken: 403 by
        # the peer or when no release of the software passes the inbound lists,
        # 409 for a software not here, or whose images were set here by hand
        # while +protect_local+ is on; +nil+ when it is taken.
        def refuse_images(token:, software:)
          refused = refuse_peer(token)
          return refused if refused
          return Refusal.new(status: 409, message: "no such software here yet; its release comes first") if software.nil?

          reasons = software.releases.kept.map { |release| @filter.reason_for(software, release.version) }
          return Refusal.new(status: 409, message: "no release of #{software.name} here yet") if reasons.empty?
          return Refusal.new(status: 403, message: "sync inbound: #{reasons.first}") if reasons.none?(&:nil?)
          if @config.protect_local? && software.software_images.where(origin: "local").exists?
            return Refusal.new(status: 409, message: "the images of #{software.name} were set here (inbound protect_local)")
          end

          nil
        end

        # What #remove did: the +status+ to answer (200, 404 or 409), the
        # removed release +versions+, whether the +software+ went too, and a
        # +message+ when nothing was removed.
        class Removal < ::Data.define(:status, :versions, :software, :message); end

        # Returns a Refusal (403) when a removal with +token+ is not taken: sync
        # inbound is off, the token belongs to no peer, or the peer may not push
        # here; +nil+ when it is.
        def refuse_removal(token:) = refuse_peer(token)

        # Removes (soft-deletes) what +peer+ pushed here of the software +name+:
        # the release +version+, or with +version+ +nil+ every release the peer
        # pushed. A release published here, or pushed by another peer, is never
        # touched. The software goes too once no release of it is left. Returns
        # a Removal: 404 when the software or version is not here, 409 when it
        # is not the peer's to remove, 200 otherwise.
        def remove(peer:, name:, version: nil)
          software = Catalog::SoftwareRepository.find_kept_by_name(name.to_s)
          return Removal.new(status: 404, versions: [], software: false, message: "no such software here") if software.nil?

          releases = software.releases.to_a
          releases = releases.select { |release| release.version == version.to_s } if version.present?
          return Removal.new(status: 404, versions: [], software: false, message: "no such version here") if releases.empty?

          own = releases.select { |release| release.synced? && release.sync_peer_id == peer.id }
          return Removal.new(status: 409, versions: [], software: false, message: "not pushed here by #{peer.label}") if own.empty?

          ActiveRecord::Base.transaction do
            own.each do |release|
              release.release_assets.each(&:soft_delete!)
              release.soft_delete!
            end
            software.soft_delete! if software.releases.reload.empty?
          end
          Removal.new(status: 200, versions: own.map(&:version), software: software.discarded?, message: nil)
        end

        private

        def refuse_peer(token)
          return Refusal.new(status: 403, message: "sync inbound is off here") unless Sync.inbound?

          peer = peer_of(token)
          return Refusal.new(status: 403, message: "this sync token belongs to no sync peer here") if peer.nil?
          return Refusal.new(status: 403, message: "inbound sync from #{peer.label} is off here") unless peer.accepts_inbound?

          nil
        end

        def candidate(name:, platform: nil, category: nil, status: nil, tags: {})
          builtin = { Catalog::Tags::STATUS => status, Catalog::Tags::CATEGORY => category }.compact
          Candidate.new(name: name.to_s, platform: platform, category: category, status: status, tags: tags.merge(builtin))
        end

        def refusal(reason, early: false, platform_known: false)
          return nil if reason.nil?
          return nil if early && reason.match?(/allowed_tags/)
          return nil if early && !platform_known && reason.match?(/allowed_platforms/)

          Refusal.new(status: 403, message: "sync inbound: #{reason}")
        end

        def protected(software, version)
          return nil unless @config.protect_local? && software

          release = software.releases.find_by(version: version)
          return nil if release.nil? || release.synced?

          Refusal.new(status: 409, message: "#{software.name} #{version} was published here by its own CI (inbound protect_local)")
        end

        def metadata_of(input)
          platform = Platform.find!(input.platform, app: input.try(:app))
          name = input.name #: String
          version = input.version #: String
          upload = Publish::Upload.new(name: name, version: version, root: Catalog::ReleaseLayout.absolute_directory(name, version))
          Publish::MetadataReader.read(platform.definition.metadata, upload)
        rescue StandardError
          {}
        end
      end
    end
  end
end
