module WarpEngine
  module Catalog
    # Reads and writes the release assets (WarpEngine::Catalog::ReleaseAsset):
    # by id, by file path and the kept assets of a software's kept releases.
    #
    #   ReleaseAssetRepository.for_relative_path("impostor/1.0/impostor.tic")
    class ReleaseAssetRepository < ApplicationRepository
      # Returns WarpEngine::Catalog::ReleaseAsset.
      def self.model = ReleaseAsset

      # Returns the kept asset +id+. Raises ActiveRecord::RecordNotFound.
      def find_kept(id) = scope.kept.find(id)

      # Finds the asset of the file at +relative+, a path relative to the file
      # container: by its exact absolute path, else by the first path ending in
      # it. Returns the WarpEngine::Catalog::ReleaseAsset or +nil+.
      def for_relative_path(relative)
        absolute = File.join(WarpEngine.config.file_container_path, relative.to_s)
        scope.find_by(path: absolute) || ending_in(relative)
      end

      # Returns the first asset (kept or not) whose path ends in
      # <tt>/entry</tt>, or +nil+.
      def ending_in(entry) = scope.where("path LIKE ?", "%/#{ReleaseAsset.sanitize_sql_like(entry.to_s)}").first

      # Returns the relation of the assets (kept or not) whose path starts with
      # +prefix+.
      def under(prefix) = scope.where("path LIKE ?", "#{ReleaseAsset.sanitize_sql_like(prefix)}%")

      # Returns the asset of +kind+ of the release +release_id+ (kept or not),
      # or a new one (not saved).
      def find_or_initialize_kind(release_id:, kind:) = scope.find_or_initialize_by(release_id: release_id, kind: kind)

      # Returns the relation of the kept assets of the release +release_id+
      # whose kind is none of +kinds+.
      def kept_of_release_except(release_id, kinds) = scope.kept.where(release_id: release_id).where.not(kind: kinds)

      # Returns the relation of the kept assets of the kept releases of
      # +software+.
      def kept_of_software(software)
        scope.kept.joins(:release).merge(Release.kept).where(releases: { software_id: software.id })
      end

      # Points the assets at +from+ (with or without a trailing slash) to +to+
      # without callbacks. Returns the number of rows changed.
      def move_path(from, to) = scope.where(path: [ from, "#{from}/" ]).update_all(path: to, updated_at: Time.current)
    end
  end
end
