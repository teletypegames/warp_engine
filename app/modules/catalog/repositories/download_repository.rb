module WarpEngine
  module Catalog
    # Reads and writes the downloads (WarpEngine::Catalog::Download): the
    # counts of the statistics and the admin screens, and the file paths a
    # moved file takes along.
    #
    #   DownloadRepository.count_since(1.week.ago)
    #   DownloadRepository.new(DownloadRepository.kept).count_since(Time.current.beginning_of_day)
    class DownloadRepository < ApplicationRepository
      # Returns WarpEngine::Catalog::Download.
      def self.model = Download

      # Returns the relation of the kept downloads.
      def kept = scope.kept

      # Returns the relation of every download, kept or not.
      def all = scope.all

      # Returns the kept download +id+. Raises ActiveRecord::RecordNotFound.
      def find_kept(id) = scope.kept.find(id)

      # Returns how many downloads the scope holds.
      def count = scope.count

      # Returns how many downloads of the scope were made at +time+ or later.
      def count_since(time) = scope.where(created_at: time..).count

      # Returns the relation of the downloads of the release +release_id+.
      def of_release(release_id) = scope.where(release_id: release_id)

      # Returns how many downloads the releases of +software+ have.
      def count_of_software(software) = scope.joins(:release).where(releases: { software_id: software.id }).count

      # Returns the relation of the downloads joined with their release's
      # software (for counts grouped by software).
      def with_software = scope.joins(release: :software)

      # Returns a Hash of release id => count of the kept downloads of the
      # releases +release_ids+.
      def kept_counts_by_release(release_ids) = scope.kept.where(release_id: release_ids).group(:release_id).count

      # Returns a Hash of file path => count of the downloads of the files
      # +paths+.
      def counts_by_file_path(paths) = scope.where(file_path: paths).group(:file_path).count

      # Returns the feed keys the downloads name, sorted.
      def feeds = scope.distinct.where.not(feed: nil).order(:feed).pluck(:feed)

      # Points the downloads of the file +entry+, and of the files under the
      # folder +entry+, to +target+ without callbacks.
      def move_file_path(entry, target)
        scope.where(file_path: entry).update_all(file_path: target)
        scope.where("file_path LIKE ?", "#{Download.sanitize_sql_like(entry)}/%")
             .update_all([ "file_path = CONCAT(?, SUBSTRING(file_path, ?))", target, entry.length + 1 ])
      end
    end
  end
end
