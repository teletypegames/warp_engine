module WarpEngine
  module Catalog
    # Reads the links of the softwares (WarpEngine::Catalog::SoftwareLink).
    #
    #   SoftwareLinkRepository.find_kept(params[:id])
    class SoftwareLinkRepository < ApplicationRepository
      # Returns WarpEngine::Catalog::SoftwareLink.
      def self.model = SoftwareLink

      # Returns the kept link +id+. Raises ActiveRecord::RecordNotFound.
      def find_kept(id) = scope.kept.find(id)

      # Returns the link of +software_id+ labelled +label+ (kept or not), or a
      # new one (not saved).
      def find_or_initialize_label(software_id:, label:) = scope.find_or_initialize_by(software_id: software_id, label: label)
    end
  end
end
