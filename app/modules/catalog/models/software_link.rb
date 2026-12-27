module WarpEngine
  module Catalog
    # A labelled link of a software to a page somewhere else (table
    # +software_links+). Needs a +url+; a +label+ left empty is filled in from
    # it (WarpEngine::Catalog::ExternalStores.label_for), and such a label
    # follows the +url+ when that changes. When the +url+ is
    # under one of WarpEngine::Catalog::ExternalStores it is the software's
    # page in that store (#store?). Soft-deletable. The git repository a software is built from is not a
    # link but its WarpEngine::Catalog::SoftwareSource.
    #
    # A new release is carried to every store: +carried_release+ is the
    # release last carried there (+carried_at+ when it was ticked), and the
    # link is #updated? while that is the software's latest stable release
    # (WarpEngine::Catalog::StoreUpdateService).
    class SoftwareLink < ApplicationRecord
      self.table_name = "software_links"
      self.ignored_columns += %w[store base_url]

      include SoftDeletable

      belongs_to :software, class_name: "WarpEngine::Catalog::Software"
      belongs_to :carried_release, optional: true, class_name: "WarpEngine::Catalog::Release"

      before_validation :fill_label
      before_save :stamp_carried, if: -> { carried_release_id_changed? && !carried_at_changed? }

      validates :label, presence: true
      validates :url, presence: true
      validate :carried_release_of_software

      # Returns the base URL of the store the link is a page of
      # (WarpEngine::Catalog::ExternalStores), or +nil+ for a plain link.
      def store_base_url = ExternalStores.base_url_of(url)

      # Returns +true+ for the software's page in a store.
      def store? = !store_base_url.nil?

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
      # is a store link, the software has a stable release, and it is not
      # #updated?.
      def update_due? = store? && !latest_release.nil? && !updated?

      ActiveSupport.run_load_hooks(:warp_engine_software_link, self)

      private

      def fill_label
        followed = url_changed? && !label_changed? && label == ExternalStores.label_for(url_was)
        self.label = ExternalStores.label_for(url) if label.blank? || followed
      end

      def stamp_carried
        self.carried_at = carried_release_id ? Time.zone.now : nil
      end

      def carried_release_of_software
        carried = carried_release
        return if carried.nil? || carried.software_id == software_id

        errors.add(:carried_release, "must be a release of the link's software")
      end
    end
  end
end
