module WarpEngine
  class Platform
    # Reads and writes the WarpEngine::Platform::RuntimeVersion records, the
    # installed versions of the web runtimes.
    #
    #   RuntimeVersionRepository.current_for(Runtime.find("emulatorjs"))
    #   RuntimeVersionRepository.find_installed("emulatorjs", "4.2.3")
    class RuntimeVersionRepository < ApplicationRepository
      # Returns WarpEngine::Platform::RuntimeVersion.
      def self.model = RuntimeVersion

      # Returns the installed version the new releases of the
      # WarpEngine::Platform::Runtime +runtime+ bind to: its
      # WarpEngine::Platform::Runtime#chosen_version, or without a choice the
      # newest installed one. +nil+ when it is not installed.
      def current_for(runtime)
        relation = scope.kept.where(name: runtime.name)
        version = runtime.chosen_version
        version ? relation.find_by(version: version) : relation.order(created_at: :desc, id: :desc).first
      end

      # Returns the kept version +id+. Raises ActiveRecord::RecordNotFound.
      def find_kept(id) = scope.kept.find(id)

      # Returns the kept version +version+ of the runtime +name+, or +nil+.
      def find_installed(name, version) = scope.kept.find_by(name: name, version: version)

      # Returns the record of +version+ of the runtime +name+, kept or not, or
      # a new unsaved one.
      def find_or_initialize(name, version) = scope.find_or_initialize_by(name: name, version: version)

      # Returns the kept versions with their components preloaded, as a
      # relation, narrowed to the runtime +name+ when present.
      def installed(name: nil)
        relation = scope.kept.includes(:runtime_components)
        name.present? ? relation.where(name: name) : relation
      end

      # Returns the kept versions of the runtime +name+ with their components,
      # newest first (the later id first within one moment), as a relation.
      def newest_first(name) = scope.kept.where(name: name).includes(:runtime_components).order(created_at: :desc, id: :desc)

      # Returns the kept versions, other than those with the ids +keep_ids+,
      # that no kept release is bound to, as an Array.
      def unbound(keep_ids) = scope.kept.where.not(id: keep_ids).reject { |version| version.releases.exists? }

      # Returns the totals of the kept versions as a Hash: +versions+ (their
      # count), +runtimes+ (the distinct runtime names) and +size_bytes+ (their
      # summed size).
      def totals
        kept = scope.kept
        { versions: kept.count, runtimes: kept.distinct.count(:name), size_bytes: kept.sum(:size_bytes) }
      end
    end
  end
end
