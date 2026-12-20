module WarpEngine
  module Ci
    # Writes application tokens into the secrets of CI repositories, so a repository
    # can publish with them.
    class SecretSyncService
      # The name of the repository secret that holds the token.
      SECRET_NAME = "application_token".freeze

      # [ci] the CI adapter, by default WarpEngine.ci
      def initialize(ci: WarpEngine.ci)
        @ci = ci
      end

      # Sets SECRET_NAME to +plain_token+ on every repository of +repositories+. A
      # failing repository is logged and skipped. Returns a Hash with the +synced+
      # repositories and the +failed+ ones (Hashes with +repository+ and +error+).
      def provision(plain_token, repositories:)
        results = { synced: [], failed: [] } #: provision_result

        Array(repositories).each do |repository|
          @ci.secret_set(repository.remote_repo_id, name: SECRET_NAME, value: plain_token)
          results[:synced] << repository
        rescue Error => e
          Rails.logger.error("[SecretSyncService] failed for #{repository.full_name}: #{e.message}")
          results[:failed] << { repository: repository, error: e.message }
        end

        results
      end

      # Deletes SECRET_NAME from every repository of +repositories+; failures are logged.
      def remove(repositories:)
        Array(repositories).each do |repository|
          @ci.secret_delete(repository.remote_repo_id, SECRET_NAME)
        rescue Error => e
          Rails.logger.warn("[SecretSyncService] delete failed for #{repository.full_name}: #{e.message}")
        end
      end

      # Deletes the secret from the repositories of +application_token+ (#repositories_for_token).
      def deprovision(application_token)
        remove(repositories: repositories_for_token(application_token))
      end

      # Replaces +application_token+: creates a copy (same owner, scopes, expiry
      # and restriction, named "... (rotated <date>)"), soft-deletes the old one and
      # provisions the new value to its repositories. When no repository takes it, the
      # old token is restored and the new one soft-deleted.
      #
      # Returns a Hash: <tt>{ rotated: true, new_token:, sync_result: }</tt>, or
      # <tt>{ rotated: false, reason:, sync_result: }</tt> (no +sync_result+ when
      # there are no repositories).
      def rotate(application_token)
        repositories = repositories_for_token(application_token)
        return { rotated: false, reason: "no repositories" } if repositories.empty?

        new_token = ActiveRecord::Base.transaction do
          created = Access::ApplicationTokenRepository.create!(
            name:         "#{application_token.name} (rotated #{Date.current})",
            owner_id:     application_token.owner_id,
            owner_type:   application_token.owner_type,
            scopes:       application_token.scopes,
            expires_at:   application_token.expires_at,
            unrestricted: application_token.unrestricted?
          )
          application_token.soft_delete!
          created
        end

        plain_token = new_token.plain_token #: String
        result = provision(plain_token, repositories: repositories)

        if result[:synced].any?
          { rotated: true, new_token: new_token, sync_result: result }
        else
          ActiveRecord::Base.transaction do
            application_token.restore!
            new_token.soft_delete!
          end
          { rotated: false, reason: "all repositories failed", sync_result: result }
        end
      end

      # The active repositories +application_token+ may publish for: none for a
      # sync token (WarpEngine::Access::ApplicationToken#sync?, it belongs to another
      # engine), every one for an unrestricted token, else those of the kept
      # softwares of its owner.
      def repositories_for_token(application_token)
        if application_token.sync?
          []
        elsif application_token.unrestricted?
          CiRepositoryRepository.active.to_a
        else
          software_ids = Catalog::SoftwareRepository.kept_ids_owned_by(owner_type: application_token.owner_type,
                                                                       owner_id: application_token.owner_id)
          CiRepositoryRepository.active_for_softwares(software_ids)
        end
      end
    end
  end
end
