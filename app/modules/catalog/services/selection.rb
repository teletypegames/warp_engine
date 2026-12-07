require "json"

module WarpEngine
  # The catalog as the feeds (WarpEngine::Feeds) see it.
  module Catalog
    # What a feed offers an anonymous caller: of every kept software of the
    # +platforms+ whose status is listed and which the access policy shows
    # without a gate, the latest stable release (WarpEngine::Catalog::Release.latest)
    # that has an asset of each of the +kinds+ whose file exists. One decision
    # shared by every feed, so a directory and a served feed always list the
    # same titles.
    #
    #   selection = WarpEngine::Catalog::Selection.new(platforms: %w[c64], kinds: %w[package])
    #   items, skips = selection.plan
    class Selection
      # One title and asset kind in the selection: the +software+, the +release+ the
      # file comes from, the asset +kind+, the WarpEngine::Catalog::ReleaseAsset
      # +asset+ and the absolute +source+ path of its file.
      Item = Struct.new(:software, :release, :kind, :asset, :source, keyword_init: true) do
        # Returns the size of the source file in bytes.
        def size = File.size(source)

        # Returns the extension of the source file in lower case, without the
        # dot (+prg+); the empty String when it has none.
        def extension = File.extname(source).delete_prefix(".").downcase

        # Returns the source path relative to +file_container_path+, as the
        # storage adapter and WarpEngine::Catalog::DownloadService take it.
        def relative_path
          Pathname.new(source).relative_path_from(Pathname.new(WarpEngine.config.file_container_path.to_s)).to_s
        end

        # Returns the uploaded <tt>metadata.json</tt> of the release (it lies next
        # to the source as <tt>NAME-VERSION.metadata.json</tt>) as a Hash, or +nil+
        # when it is missing or not JSON.
        def metadata
          path = File.join(File.dirname(source), "#{software.name}-#{release.version}.metadata.json")
          File.file?(path) ? JSON.parse(File.read(path)) : nil
        rescue JSON::ParserError
          nil
        end
      end

      # A software that offers nothing, with the +reason+.
      Skip = Struct.new(:software, :reason, keyword_init: true) do
        # Returns <tt>"name: reason"</tt>.
        def to_s = "#{software.name}: #{reason}"
      end

      # The platform names, asset kinds and status keys of the selection (Arrays of
      # Strings; empty +statuses+ means the default visible ones).
      attr_reader :platforms, :kinds, :statuses

      # [platforms] the platform names
      # [kinds]     the WarpEngine::Catalog::ReleaseAsset kinds, in the order they are considered
      # [statuses]  the status keys listed; empty for the default visible ones
      def initialize(platforms:, kinds:, statuses: [])
        @platforms = Array(platforms).map(&:to_s)
        @kinds = Array(kinds).map(&:to_s)
        @statuses = Array(statuses).map(&:to_s)
      end

      # Returns the status keys listed: #statuses, or the default visible keys
      # of WarpEngine::Catalog::SoftwareStatus.
      def listed_statuses
        statuses.presence || WarpEngine::Catalog::SoftwareStatus.default_visible_keys
      end

      # Returns the candidates: the kept softwares of the platforms with a
      # listed status that the access policy shows an anonymous caller, oldest
      # first, with their releases, assets and images loaded.
      def candidates
        listed = listed_statuses
        return WarpEngine::Catalog::Software.none if listed.empty? || platforms.empty?

        WarpEngine.access_policy.visible_software_scope(subject: nil)
                  .where(platform: platforms, status: listed)
                  .includes({ releases: :release_assets }, { software_images: :image })
                  .order(:created_at, :id)
      end

      # Returns one <tt>[reason, item]</tt> pair for each kind of the selection, in
      # the order of #kinds: <tt>[nil, Item]</tt> when +software+ offers it,
      # <tt>[reason, nil]</tt> when it does not. A gated software gives the
      # single pair <tt>["gated", nil]</tt>.
      def consider(software)
        return [ [ "gated", nil ] ] if WarpEngine.access_policy.access_for(software: software, subject: nil).gated

        kinds.map do |kind|
          release, source = latest_with_asset(software, kind)
          next [ "no #{kind} asset in any release", nil ] if release.nil?

          asset = release.release_assets.find { |candidate| candidate.kind == kind }
          [ nil, Item.new(software: software, release: release, kind: kind, asset: asset, source: source) ]
        end
      end

      # Returns <tt>[items, skips]</tt>: every Item in the selection, in the order of
      # #candidates and #kinds, and a Skip for each candidate that offers no kind.
      def plan
        items = []
        skips = []
        candidates.each do |software|
          pairs = consider(software)
          found = pairs.filter_map(&:last)
          skips << Skip.new(software: software, reason: pairs.filter_map(&:first).join("; ")) if found.empty?
          items.concat(found)
        end
        [ items, skips ]
      end

      # Returns every Item in the selection (the first half of #plan).
      def items = plan.first

      # Returns the Items of the software with the id +software_id+, or an
      # empty Array when it is not in the selection.
      def items_of(software_id)
        software = candidates.find_by(id: software_id)
        software ? consider(software).filter_map(&:last) : []
      end

      # Returns why +release+ is not for this selection, as a sentence, or
      # +nil+ when it is: its software is not on one of the #platforms, or
      # the public rule refuses it (WarpEngine::Catalog::PublicRule, with
      # #listed_statuses as the statuses that may go out). The
      # Release-by-release face of #plan.
      def reason(release)
        software = release.software
        return "the release has no software" if software.nil?
        return "the #{software.platform} platform is not in the selection" unless platforms.include?(software.platform)

        PublicRule.new.reason(release, listed: listed_statuses)
      end

      # Returns +true+ when #reason has nothing against +release+.
      def admits?(release) = reason(release).nil?

      private

      def latest_with_asset(software, kind)
        sources = {}
        software.releases.each do |release|
          asset = release.release_assets.find { |candidate| candidate.kind == kind }
          path = asset && absolute(asset.path)
          sources[release] = path if path && File.file?(path)
        end
        release = WarpEngine::Catalog::Release.latest(sources.keys)
        release ? [ release, sources[release] ] : nil
      end

      def absolute(path)
        Pathname.new(path).absolute? ? path : File.join(WarpEngine.config.file_container_path, path)
      end
    end
  end
end
