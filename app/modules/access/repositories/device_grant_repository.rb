module WarpEngine
  class Access
    # Reads and writes the WarpEngine::Access::DeviceGrant records, the device
    # sign-ins of WarpEngine::Access::DeviceGrantService.
    #
    #   DeviceGrantRepository.find_pending_by_user_code("abcd-efgh")
    #   DeviceGrantRepository.find_by_device_code(params[:device_code])
    class DeviceGrantRepository < ApplicationRepository
      # Returns WarpEngine::Access::DeviceGrant.
      def self.model = DeviceGrant

      # Finds the pending (unanswered, unexpired) grant for the user +code+ as a
      # person typed it; case, spaces and dashes do not matter
      # (WarpEngine::Access::DeviceGrant.normalize_user_code). Returns the
      # WarpEngine::Access::DeviceGrant or +nil+.
      def find_pending_by_user_code(code)
        scope.pending.find_by(user_code: DeviceGrant.normalize_user_code(code))
      end

      # Returns the grant whose device code is +code+, in any state, or +nil+.
      def find_by_device_code(code) = scope.find_by(device_code: code.to_s)

      # Returns the grants as a relation, narrowed by +state+: +pending+,
      # +approved+ or +denied+; anything else keeps all.
      def listing(state: nil)
        case state
        when "pending"  then scope.pending
        when "approved" then scope.where.not(approved_at: nil)
        when "denied"   then scope.where.not(denied_at: nil)
        else scope
        end
      end

      # Clears the uncollected plain +issued_token+ of every expired grant.
      # Returns the number of grants updated.
      def sweep_expired!
        scope.where(expires_at: ...Time.current).where.not(issued_token: nil).update_all(issued_token: nil)
      end
    end
  end
end
