module WarpEngine
  module Catalog
    # A labelled link of a software to a page somewhere else (table
    # +software_links+). Needs a +label+ and a +url+. Its +kind+ is +link+ (a
    # plain link) or +store+: the software's page in a store somewhere else,
    # whose +storefront+ names one of WarpEngine::Catalog::Storefronts, so a
    # client can show it apart. Soft-deletable. The git repository a software
    # is built from is not a link but its WarpEngine::Catalog::SoftwareSource.
    #
    # A store link with +track_updates+ is one a new release is carried to by
    # hand: +carried_release+ is the release last carried there (+carried_at+
    # when it was ticked), and the link is #updated? while that is the
    # software's latest stable release. A new store link takes
    # +track_updates+ from its storefront unless it is given.
    class SoftwareLink < ApplicationRecord
      self.table_name = "software_links"

      # The kinds of a link.
      KINDS = %w[link store].freeze

      include SoftDeletable

      belongs_to :software, class_name: "WarpEngine::Catalog::Software"
      belongs_to :carried_release, optional: true, class_name: "WarpEngine::Catalog::Release"

      attribute :track_updates, :boolean, default: nil

      validates :label, presence: true
      validates :url, presence: true
      validates :kind, inclusion: { in: KINDS }
      validate :storefront_matches_kind
      validate :tracking_matches_kind
      validate :carried_release_of_software

      before_validation :default_track_updates

      # Returns +true+ for a store link.
      def store? = kind == "store"

      # Returns the WarpEngine::Catalog::Storefronts::Storefront of a store
      # link, or +nil+.
      def storefront_record = store? ? Storefronts.find(storefront) : nil

      # Returns the software's latest stable WarpEngine::Catalog::Release
      # (WarpEngine::Catalog::ReleaseChannel.latest), or +nil+.
      def latest_release = ReleaseChannel.latest(software.releases.to_a)

      # Whether the release last carried to the store is the latest stable
      # one: +false+ without a carried release or a stable release.
      def updated?
        latest = latest_release
        !latest.nil? && carried_release_id == latest.id
      end

      # Whether the link waits for a release to be carried to its store: it
      # follows its updates, the software has a stable release, and it is
      # not #updated?.
      def update_due? = track_updates? && !latest_release.nil? && !updated?

      ActiveSupport.run_load_hooks(:warp_engine_software_link, self)

      private

      def default_track_updates
        return unless track_updates.nil?

        self.track_updates = store? && storefront_record&.track_updates == true
      end

      def tracking_matches_kind
        errors.add(:track_updates, "is only for a store link") if track_updates? && !store?
      end

      def carried_release_of_software
        carried = carried_release
        return if carried.nil? || carried.software_id == software_id

        errors.add(:carried_release, "must be a release of the link's software")
      end

      def storefront_matches_kind
        if store?
          errors.add(:storefront, "must be one of #{Storefronts.keys.join(', ').presence || '(none declared)'}") unless Storefronts.exists?(storefront)
        elsif storefront.present?
          errors.add(:storefront, "is only for a store link")
        end
      end
    end
  end
end
