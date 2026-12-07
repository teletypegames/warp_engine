module WarpEngine
  class Access
    # Reads and writes the WarpEngine::Access::ApplicationToken records: the
    # bearer credentials of the CI, the clients, the Admin API and the sync
    # peers.
    #
    #   ApplicationTokenRepository.authenticate(token, required_scope: "update")
    #   ApplicationTokenRepository.create!(name: "CI", owner_type: "User", owner_id: 1, scopes: [ "update" ])
    class ApplicationTokenRepository < ApplicationRepository
      # Returns WarpEngine::Access::ApplicationToken.
      def self.model = ApplicationToken

      # Finds the active token whose digest matches the plain +token+.
      #
      # [required_scope] a scope the token must carry, an Array of scopes of
      #                  which it must carry one, or +nil+ for any
      #
      # Returns the WarpEngine::Access::ApplicationToken, or +nil+ when +token+
      # is blank, unknown, revoked, expired or lacks the scope.
      def authenticate(token, required_scope: nil)
        return nil if token.blank?

        record = scope.active.find_by(token_digest: ApplicationToken.digest(token))
        return nil if record.nil?
        return nil if required_scope.present? && !Array(record.scopes).intersect?(Array(required_scope))

        record
      end

      # Returns the active (kept, unexpired) token +id+. Raises
      # ActiveRecord::RecordNotFound.
      def find_active(id) = scope.active.find(id)

      # Returns the kept tokens as a relation, narrowed by
      #
      # [state] +active+ (unexpired) or +expired+; anything else keeps all
      # [kind]  +clients+ (WarpEngine::Access::ApplicationToken::CATALOG_SCOPE),
      #         +admin+ (any Admin API scope), +sync+
      #         (WarpEngine::Access::ApplicationToken::SYNC_SCOPE) or
      #         +publishing+ (none of these); anything else keeps all
      def listing(state: nil, kind: nil)
        relation = scope.kept
        relation = case state
        when "active"  then relation.where("expires_at IS NULL OR expires_at > ?", Time.current)
        when "expired" then relation.where(expires_at: ..Time.current)
        else relation
        end
        case kind
        when "clients"    then relation.where(contains(ApplicationToken::CATALOG_SCOPE))
        when "admin"      then relation.where(admin_sql)
        when "sync"       then relation.where(contains(ApplicationToken::SYNC_SCOPE))
        when "publishing"
          relation.where("NOT #{contains(ApplicationToken::CATALOG_SCOPE)} AND NOT (#{admin_sql}) " \
                         "AND NOT #{contains(ApplicationToken::SYNC_SCOPE)}")
        else relation
        end
      end

      private

      def contains(token_scope)
        pattern = "%#{ApplicationToken.sanitize_sql_like(token_scope.to_json)}%"
        ApplicationToken.sanitize_sql_array([ "COALESCE(scopes, '[]') LIKE ?", pattern ])
      end

      def admin_sql
        ApplicationToken::ADMIN_SCOPES.map { |token_scope| contains(token_scope) }.join(" OR ")
      end
    end
  end
end
