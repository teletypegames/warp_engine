module WarpEngine
  class Access
    # Creates, revokes and rotates WarpEngine::Access::ApplicationToken records and keeps
    # the token secret of the matching CI repositories in step (see SecretSyncService).
    class ApplicationTokenService
      # The outcome of #create: the +token+ (saved or carrying its validation
      # errors) and the +sync+ result of provisioning it to the CI, or +nil+ when
      # nothing was provisioned.
      class Result < Struct.new(:token, :sync, keyword_init: true)
        # Whether the token was saved.
        def created? = token.persisted?
      end

      # [ci] the CI adapter, by default WarpEngine.ci
      def initialize(ci: WarpEngine.ci)
        @ci = ci
      end

      # Saves a new WarpEngine::Access::ApplicationToken from +attributes+ and, when it
      # saved, provisions it to its repositories (#provision). Returns a Result.
      def create(attributes)
        token = ApplicationToken.new(attributes)
        return Result.new(token: token, sync: nil) unless token.save

        Result.new(token: token, sync: provision(token))
      end

      # Writes the plain value of +token+ as the repository secret of every active
      # repository the token may publish for. Returns the SecretSyncService#provision
      # result, or +nil+ when the CI is not configured or there are no repositories.
      def provision(token)
        return nil unless @ci.configured?

        service = Ci::SecretSyncService.new(ci: @ci)
        repositories = service.repositories_for_token(token)
        return nil if repositories.empty?

        plain = token.plain_token #: String
        service.provision(plain, repositories: repositories)
      end

      # Removes the repository secrets of +token+ (when the CI is configured) and
      # soft-deletes the token.
      def revoke(token)
        Ci::SecretSyncService.new(ci: @ci).deprovision(token) if @ci.configured?
        token.revoke!
      end

      # Replaces +token+ with a new one and provisions it; see SecretSyncService#rotate.
      def rotate(token)
        Ci::SecretSyncService.new(ci: @ci).rotate(token)
      end
    end
  end
end
