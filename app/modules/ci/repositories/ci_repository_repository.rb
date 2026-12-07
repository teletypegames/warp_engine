module WarpEngine
  module Ci
    # Reads and writes the WarpEngine::Ci::Repository records, the CI
    # repositories the engine mirrors from the CI server. Named after the
    # +ci_repositories+ table so that it does not read as
    # "RepositoryRepository".
    #
    #   CiRepositoryRepository.active_with_software
    #   CiRepositoryRepository.find_or_initialize_by_remote_repo_id(42)
    class CiRepositoryRepository < ApplicationRepository
      # Returns WarpEngine::Ci::Repository.
      def self.model = Repository

      # Returns the kept repository +id+. Raises ActiveRecord::RecordNotFound.
      def find_kept(id) = scope.kept.find(id)

      # Returns the active (kept and active) repositories as a relation.
      def active = scope.active

      # Returns the active repositories with their softwares preloaded, as a
      # relation.
      def active_with_software = scope.active.includes(:software)

      # Returns the active repositories building one of the softwares
      # +software_ids+, as an Array.
      def active_for_softwares(software_ids) = scope.active.where(software_id: software_ids).to_a

      # Returns the active repository building the WarpEngine::Catalog::Software
      # +software+, or +nil+.
      def find_active_for(software) = scope.active.find_by(software: software)

      # Returns the active repository +owner+/+name+ building the
      # WarpEngine::Catalog::Software +software+, or +nil+.
      def find_active_by_full_name(software:, owner:, name:)
        scope.kept.find_by(software: software, active: true, repo_owner: owner, repo_name: name)
      end

      # Returns the record of the CI repository +id+ (the CI's repository id),
      # or a new unsaved one.
      def find_or_initialize_by_remote_repo_id(id) = scope.find_or_initialize_by(woodpecker_repo_id: id)

      # Returns the kept repository of the CI repository +id+. Raises
      # ActiveRecord::RecordNotFound.
      def find_kept_by_remote_repo_id!(id) = scope.kept.find_by!(woodpecker_repo_id: id)

      # Returns the kept repositories whose CI repository id is not among
      # +remote_ids+ (gone from the CI server), as a relation.
      def orphans(remote_ids) = scope.kept.where.not(woodpecker_repo_id: remote_ids)

      # Returns the kept repositories as a relation, narrowed to the +platform+
      # (when present) and to the +active+ flag (unless +nil+).
      def listing(platform: nil, active: nil)
        relation = scope.kept
        relation = relation.where(platform: platform) if platform.present?
        relation = relation.where(active: active) unless active.nil?
        relation
      end
    end
  end
end
