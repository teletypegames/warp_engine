module WarpEngine
  module Catalog
    # One file of a release: its +kind+ (one of KINDS, unique within the
    # release) and the absolute +path+ of the file in the file container.
    # Soft-deletable; saving or deleting one refreshes the feeds (directories) of the
    # software's platform.
    class ReleaseAsset < ApplicationRecord
      # Every asset kind, in catalog order (WarpEngine::AssetKinds.names).
      KINDS = AssetKinds.names.freeze

      include SoftDeletable
      include Feeds::FeedRefreshing

      belongs_to :release, class_name: "WarpEngine::Catalog::Release"

      enum :kind, KINDS.index_by { |kind| kind }

      validates :path, presence: true
      validates :kind, uniqueness: { scope: :release_id }

      # Sets the kind, an old kind name read as its new one
      # (WarpEngine::AssetKinds.canonical).
      def kind=(value)
        super(value.nil? ? nil : AssetKinds.canonical(value)) # steep:ignore ArgumentTypeMismatch
      end

      # Returns the platform of the release's software, whose feeds to refresh.
      def feed_platform = release&.software&.platform

      ActiveSupport.run_load_hooks(:warp_engine_release_asset, self)
    end
  end
end
