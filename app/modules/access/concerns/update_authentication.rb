module WarpEngine
  class Access
    # Controller concern that authorizes the CI-facing write endpoints.
    #
    # The credential travels in the <tt>X-Update-Secret</tt> header. With
    # <tt>application_token_source: :database</tt> it must be an active
    # WarpEngine::Access::ApplicationToken carrying the required scope, or one of them
    # when the action names several (which then becomes
    # +current_application_token+; the private +sync_request?+ tells a token of
    # another engine, WarpEngine::Access::ApplicationToken::SYNC_SCOPE); otherwise it is
    # compared in constant time with the configured +update_secret+. When +enforce_software_ownership+ is on, the
    # private helpers +software_ownership_authorized?+ and
    # +claim_software_ownership+ restrict a restricted token to the softwares its
    # owner owns, and give unowned softwares to that owner on first publish.
    module UpdateAuthentication
      extend ActiveSupport::Concern

      private

      attr_reader :current_application_token

      def update_authorized?(required_scope:)
        token = request.headers["X-Update-Secret"].presence
        return false if token.blank?

        case WarpEngine.config.application_token_source
        when :database then database_token_authorized?(token, required_scope)
        else env_secret_authorized?(token)
        end
      end

      def sync_request?
        current_application_token&.sync? == true
      end

      def env_secret_authorized?(token)
        expected = WarpEngine.config.update_secret

        expected.present? && ActiveSupport::SecurityUtils.secure_compare(token, expected)
      end

      def database_token_authorized?(token, required_scope)
        if WarpEngine.config.application_token_owner_class.blank?
          Rails.logger.error("[#{self.class.name}] application_token_source=:database but application_token_owner_class is not set — rejecting every request")
          return false
        end

        record = WarpEngine::Access::ApplicationToken.authenticate(token, required_scope: required_scope)
        return false if record.nil?

        record.touch_last_used!
        @current_application_token = record
        true
      end

      def software_ownership_authorized?(name)
        return true unless WarpEngine.config.enforce_software_ownership

        token = current_application_token
        return true if token.nil? || token.unrestricted?

        software = WarpEngine::Catalog::Software.kept.find_by(name: name)
        return true if software.nil? || software.owner_id.nil?

        software.owner_type == token.owner_type && software.owner_id == token.owner_id
      end

      def claim_software_ownership(name)
        token = current_application_token
        return if token.nil? || token.unrestricted?

        software = WarpEngine::Catalog::Software.kept.find_by(name: name)
        return if software.nil? || software.owner_id.present?

        software.update_columns(owner_type: token.owner_type, owner_id: token.owner_id)
      end
    end
  end
end
