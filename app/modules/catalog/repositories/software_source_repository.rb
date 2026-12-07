module WarpEngine
  module Catalog
    # Reads and writes the software sources (WarpEngine::Catalog::SoftwareSource):
    # the source of a software and the ones due for a verification.
    #
    #   SoftwareSourceRepository.for_software(software)
    #   SoftwareSourceRepository.due_for_verification(30.days)
    class SoftwareSourceRepository < ApplicationRepository
      # Returns WarpEngine::Catalog::SoftwareSource.
      def self.model = SoftwareSource

      # Returns the relation of the kept sources.
      def kept = scope.kept

      # Returns the kept source +id+, or +nil+.
      def find_kept_by_id(id) = scope.kept.find_by(id: id)

      # Returns +true+ when +software+ has a kept source.
      def kept_for?(software) = scope.kept.exists?(software: software)

      # Returns the source of +software+: the kept one, else the latest
      # soft-deleted one brought back in memory (not saved), else a new one.
      def for_software(software)
        scope.kept.find_by(software_id: software.id) ||
          scope.where(software_id: software.id).order(deleted_at: :desc).first&.tap { |source| source.deleted_at = nil } ||
          SoftwareSource.new(software: software)
      end

      # Returns the relation of the kept sources never verified or verified
      # longer than +older_than+ (a duration) ago.
      def due_for_verification(older_than)
        scope.kept.where(verified_at: nil).or(scope.kept.where(verified_at: ...older_than.ago))
      end
    end
  end
end
