module WarpEngine
  module Local
    # Reads and writes the states of the local providers
    # (WarpEngine::Local::ProviderState).
    #
    #   ProviderStateRepository.for("gitea").mark!("starting")
    #   ProviderStateRepository.ready_with_role(:scm)&.provider
    class ProviderStateRepository < ApplicationRepository
      # Returns WarpEngine::Local::ProviderState.
      def self.model = ProviderState

      # Returns the record of +key+, created (+off+) with the role of its
      # provider class when there is none. Raises ArgumentError for an unknown
      # key.
      def for(key)
        klass = Providers.find(key) or raise ArgumentError, "no local provider #{key}"
        scope.find_or_create_by!(key: klass.key) { |record| record.role = klass.role.to_s }
      end

      # Returns the record of +key+, or +nil+ when the provider never started.
      def find_by_key(key) = scope.find_by(key: key.to_s)

      # Returns every record as a Hash by +key+.
      def by_key = scope.index_by(&:key) # steep:ignore BlockTypeMismatch

      # Returns the +ready+ record with +role+, or +nil+.
      def ready_with_role(role) = scope.ready.find_by(role: role.to_s)

      # Returns the keys of the providers that are not +off+.
      def on_keys = scope.where.not(state: %w[off]).pluck(:key)

      # Returns the key of a provider with +role+ that is not +off+, or +nil+.
      def on_key_with_role(role) = scope.where(role: role.to_s).where.not(state: "off").pick(:key)
    end
  end
end
