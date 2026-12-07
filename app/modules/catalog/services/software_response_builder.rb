module WarpEngine
  module Catalog
    # Mixin of the catalog services: builds the catalog entry of a software and
    # reads through the access policy, falling back to the safe answer when the
    # policy raises.
    module SoftwareResponseBuilder
      private

      # Renders +software+ with WarpEngine::Catalog::SoftwareDetailSerializer: its listed
      # +releases+ (every channel but +dev+) newest first, the latest release for
      # a caller asking for +channel+ (WarpEngine::Catalog::Release.latest: +stable+, or
      # +beta+ too), the web playable release (the latest, when it plays on the
      # web: ReleaseSerializer.play_url), the download totals from
      # +download_counts+ (release id => count) and the access of +subject+.
      # Returns a Hash.
      def build_response(software, releases, download_counts, subject: nil, channel: WarpEngine::Catalog::ReleaseChannel::STABLE)
        sorted = releases.reject(&:dev?).sort_by { |r| r.created_at || Time.at(0) }.reverse
        latest = WarpEngine::Catalog::Release.latest(releases, channel: channel)

        web_playable = latest if latest && WarpEngine::Catalog::ReleaseSerializer.play_url(latest).present?
        total_downloads = releases.sum { |r| download_counts.fetch(r.id, 0) }

        WarpEngine::Catalog::SoftwareDetailSerializer.render_as_hash(software,
          releases:        sorted,
          latest:          latest,
          web_playable:    web_playable,
          total_downloads: total_downloads,
          download_counts: download_counts,
          access:          access_for(software, subject)
        )
      end

      # The WarpEngine::Access of +subject+ to +software+ from the access policy;
      # a gated, not entitled Access when the policy raises (the error is logged).
      def access_for(software, subject)
        WarpEngine.access_policy.access_for(software: software, subject: subject)
      rescue StandardError => e

        Rails.logger.error("[WarpEngine::Access::Policy] #{e.class}: #{e.message}")
        WarpEngine::Access.new(gated: true, entitled: false)
      end

      # The softwares the access policy shows +subject+; an empty relation when
      # the policy raises (the error is logged).
      def visible_scope(subject)
        WarpEngine.access_policy.visible_software_scope(subject: subject)
      rescue StandardError => e
        Rails.logger.error("[WarpEngine::Access::Policy] #{e.class}: #{e.message}")
        WarpEngine::Catalog::Software.none
      end

      # Returns a Hash of release id => count of kept downloads for +release_ids+.
      def download_counts_for(release_ids)
        return {} if release_ids.empty?
        WarpEngine::Catalog::Download.kept.where(release_id: release_ids).group(:release_id).count
      end
    end
  end
end
