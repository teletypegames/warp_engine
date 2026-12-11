module WarpEngine
  module Catalog
    # Reads and writes the releases (WarpEngine::Catalog::Release): the kept
    # ones by id, the ones of a software, the development builds and the
    # bindings to a runtime version.
    #
    #   ReleaseRepository.find_kept_by_id(params[:id])
    #   ReleaseRepository.dev_builds.to_a
    class ReleaseRepository < ApplicationRepository
      # Returns WarpEngine::Catalog::Release.
      def self.model = Release

      # Returns the relation of the kept releases.
      def kept = scope.kept

      # Returns the relation of every release, kept or not.
      def all = scope.all

      # Returns the newest kept releases of kept software, newest first, with
      # their software loaded: those in +channels+, of software on
      # +platforms+ (empty for all) and named +name+ (when given), at most
      # +limit+.
      def newest(channels:, platforms: [], name: nil, limit: 50)
        softwares = Software.kept
        softwares = softwares.where(platform: platforms) if platforms.any?
        softwares = softwares.where(name: name) if name
        scope.kept.where(channel: channels).where(software_id: softwares.select(:id))
             .includes(:software).order(created_at: :desc, id: :desc).limit(limit)
      end

      # Returns the kept release +id+, or +nil+.
      def find_kept_by_id(id) = scope.kept.find_by(id: id)

      # Returns the kept release +id+ of a kept software. Raises
      # ActiveRecord::RecordNotFound.
      def find_kept_of_kept_software(id) = scope.kept.joins(:software).merge(Software.kept).find(id)

      # Returns the release of +software_id+ with +version+ (kept or not), or a
      # new one (not saved).
      def find_or_initialize_version(software_id:, version:)
        scope.find_or_initialize_by(software_id: software_id, version: version)
      end

      # Returns the relation of the releases (kept or not) of the software
      # +software_id+.
      def of_software(software_id) = scope.where(software_id: software_id)

      # Returns the relation of the releases (kept or not) of the softwares
      # named +names+.
      def of_software_named(names) = scope.where(software_id: Software.where(name: names).select(:id))

      # Returns the relation of the kept development builds
      # (WarpEngine::Catalog::ReleaseChannel::DEV) with their software and
      # assets loaded.
      def dev_builds = scope.kept.where(channel: ReleaseChannel::DEV).includes(:software, :release_assets)

      # Returns the relation of the kept releases that play in a runtime
      # version.
      def bound_to_runtime = scope.kept.where.not(runtime_version_id: nil)

      # Returns the relation of the kept releases that play in no runtime
      # version.
      def unbound_to_runtime = scope.kept.where(runtime_version_id: nil)

      # Binds the releases +ids+ to the runtime version +runtime_version_id+
      # without callbacks. Returns the number of rows changed.
      def rebind_runtime(ids, runtime_version_id)
        scope.where(id: ids).update_all(runtime_version_id: runtime_version_id, updated_at: Time.current)
      end
    end
  end
end
