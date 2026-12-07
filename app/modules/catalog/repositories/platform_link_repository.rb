module WarpEngine
  module Catalog
    # Reads the platform links (WarpEngine::Catalog::PlatformLink).
    #
    #   PlatformLinkRepository.for_platform("tic80")
    class PlatformLinkRepository < ApplicationRepository
      # Returns WarpEngine::Catalog::PlatformLink.
      def self.model = PlatformLink

      # Returns the relation of the kept links, narrowed to +platform+ when it
      # is given.
      def kept(platform: nil)
        platform.present? ? scope.kept.where(platform: platform) : scope.kept
      end

      # Returns the kept link +id+. Raises ActiveRecord::RecordNotFound.
      def find_kept(id) = scope.kept.find(id)

      # Returns the kept links of +platform+ in position order, as an Array.
      def for_platform(platform) = scope.kept.ordered.where(platform: platform).to_a
    end
  end
end
