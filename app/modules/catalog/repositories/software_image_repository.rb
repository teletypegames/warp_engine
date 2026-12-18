module WarpEngine
  module Catalog
    # Reads and writes the images of the softwares
    # (WarpEngine::Catalog::SoftwareImage) through the base methods
    # (+find+, +create!+, +transaction+).
    #
    #   SoftwareImageRepository.find(params[:id])
    class SoftwareImageRepository < ApplicationRepository
      # Returns WarpEngine::Catalog::SoftwareImage.
      def self.model = SoftwareImage

      # Returns how many softwares show the library image +image_id+.
      def self.count_for_image(image_id) = model.where(image_id: image_id).count
    end
  end
end
