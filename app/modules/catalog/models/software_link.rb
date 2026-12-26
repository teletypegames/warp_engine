module WarpEngine
  module Catalog
    # A labelled link of a software to a page somewhere else (table
    # +software_links+). Needs a +label+ and a +url+. With +store+ it is the
    # software's page in a store somewhere else, and +base_url+ is that
    # store's home (<tt>https://csdb.dk</tt>): the links of one store have the
    # same one. Left empty, it is taken from the +url+; a plain link has none.
    # Soft-deletable. The git repository a software is built from is not a
    # link but its WarpEngine::Catalog::SoftwareSource.
    #
    # A new release is carried to every store: +carried_release+ is the
    # release last carried there (+carried_at+ when it was ticked), and the
    # link is #updated? while that is the software's latest stable release
    # (WarpEngine::Catalog::StoreUpdateService).
    class SoftwareLink < ApplicationRecord
      self.table_name = "software_links"
      self.ignored_columns += %w[kind storefront track_updates]

      include SoftDeletable

      belongs_to :software, class_name: "WarpEngine::Catalog::Software"
      belongs_to :carried_release, optional: true, class_name: "WarpEngine::Catalog::Release"

      validates :label, presence: true
      validates :url, presence: true
      validates :base_url, format: { with: %r{\Ahttps?://[^/\s]+\S*\z}, message: "must be the http(s) address of the store" }, if: :store?
      validate :carried_release_of_software

      before_validation :complete_base_url

      # Returns +base_url+ as it is kept: +address+ without the space around
      # it and the slash at its end, or +nil+ when nothing is left.
      def self.normalize_base_url(address) = address.to_s.strip.sub(%r{/+\z}, "").presence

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

      def complete_base_url
        self.base_url = store? ? self.class.normalize_base_url(base_url) || url.to_s[%r{\Ahttps?://[^/\s?#]+}] : nil
      end

      def carried_release_of_software
        carried = carried_release
        return if carried.nil? || carried.software_id == software_id

        errors.add(:carried_release, "must be a release of the link's software")
      end
    end
  end
end
