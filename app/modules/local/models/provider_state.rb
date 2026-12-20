module WarpEngine
  module Local
    # The state of one local provider (table +local_providers+): its +key+
    # (a WarpEngine::Local::Providers class), its +role+, its +state+ (one of
    # STATES), the +settings+ it stored (URLs, user names) and its +secrets+
    # (tokens, passwords), kept encrypted like a sync peer's secret
    # (WarpEngine::Feeds::Sync::SecretBox), and the +last_error+.
    class ProviderState < ApplicationRecord
      self.table_name = "local_providers"

      # The states: never started, starting, answering and set up, stopped, broken.
      STATES = %w[off starting ready stopped failed].freeze

      validates :key, presence: true, uniqueness: true
      validates :role, presence: true
      validates :state, inclusion: { in: STATES }

      scope :ready, -> { where(state: "ready") }

      # Returns the WarpEngine::Local::Provider working on this record.
      def provider
        klass = Providers.find(key) #: singleton(Provider)
        klass.new(self)
      end

      # Returns +true+ while it answers and is set up.
      def ready? = state == "ready"

      # Returns the secrets as a Hash (empty when none are stored or they do not decrypt).
      def secrets
        plain = Feeds::Sync::SecretBox.decrypt(self[:secrets])
        plain ? JSON.parse(plain) : {}
      rescue JSON::ParserError
        {}
      end

      # Stores +value+ (a Hash) encrypted.
      def secrets=(value)
        self[:secrets] = Feeds::Sync::SecretBox.encrypt(JSON.generate(value.to_h))
      end

      # Records the state +state+ and the error +message+ (or none).
      def mark!(state, message = nil)
        update!(state: state, last_error: message&.to_s&.truncate(2000))
      end
    end
  end
end
