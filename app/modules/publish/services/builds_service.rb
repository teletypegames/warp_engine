module WarpEngine
  module Publish
    # Answers what assets each platform builds and which ones the releases of a
    # software have or lack.
    class BuildsService
      # Returns a Hash: +platforms+ maps each platform name to its +label+,
      # expected +kinds+, +required+ and +optional+ kinds; +allKinds+ lists every
      # WarpEngine::Catalog::ReleaseAsset kind.
      def index
        described = {} #: Hash[String, platform_kinds]
        platforms = Platform.all.each_with_object(described) do |platform, hash|
          hash[platform.name] = { label: platform.label, kinds: platform.expected_kinds,
                                  required: platform.required_kinds, optional: platform.optional_kinds }
        end

        all_kinds = Catalog::ReleaseAsset::KINDS

        { platforms: platforms, allKinds: all_kinds }
      end

      # Returns the asset state of the kept software +name+: its +platform+, the
      # +expected+ kinds, and +releases+ mapping each version (most recently
      # updated first) to its +actual+ kinds and the +missing+ ones (optional kinds
      # and the kinds the software disables excluded). Raises ActiveRecord::RecordNotFound for an unknown software and
      # ArgumentError for an unknown platform.
      def show(name)
        software = Catalog::SoftwareRepository.find_kept_by_name!(name)
        platform = Platform.find!(software.platform, app: software.try(:app)).without(software.disabled_kinds)
        expected = platform.expected_kinds

        releases = software.releases.includes(:release_assets).order(updated_at: :desc)

        listed = {} #: Hash[String, release_kinds]
        release_data = releases.each_with_object(listed) do |release, hash|
          actual = release.release_assets.map(&:kind)
          version = release.version #: String
          hash[version] = {
            actual: actual,
            missing: expected - actual - platform.optional_kinds
          }
        end

        {
          platform: software.platform,
          expected: expected,
          releases: release_data
        }
      end
    end
  end
end
