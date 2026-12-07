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
    end
  end
end
