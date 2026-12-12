module WarpEngine
  module Catalog
    # Reads and changes the audience rules (WarpEngine::Catalog::Audiences):
    # what the admin page and the Admin API show and write. A change is an
    # override row (WarpEngine::Catalog::AudienceRule); resetting deletes it,
    # and the host's code holds again.
    class AudienceService
      # One audience as the admin sees it: its +key+, the +source+ of the
      # rule in force (+:admin+ or +:code+), the +rule+ in force and the
      # +code_rule+ the host's code declares (WarpEngine::Catalog::TagRule each).
      Entry = ::Data.define(:key, :source, :rule, :code_rule)

      # Returns an Entry for every audience, in the order of
      # WarpEngine::Catalog::Audiences::KEYS.
      def list = Audiences::KEYS.map { |key| entry(key) }

      # Returns the Entry of the audience +key+. Raises ArgumentError for a
      # key that is no audience.
      def entry(key)
        key = Audiences.checked(key)
        override = Audiences.override(key)
        code = Audiences.code_rule(key)
        Entry.new(key: key, source: override ? :admin : :code, rule: override&.rule || code, code_rule: code)
      end

      # Overrides the rule of the audience +key+ with +allow+ and +deny+ (lists
      # or Strings of <tt>tag:value</tt> entries) and returns its Entry.
      # Raises ArgumentError for a key that is no audience or a malformed
      # entry, ActiveRecord::RecordInvalid for an unknown tag or value.
      def update(key:, allow:, deny:)
        record = AudienceRuleRepository.find_or_initialize(Audiences.checked(key))
        record.allow = allow
        record.deny = deny
        record.save!
        entry(key)
      end

      # Deletes the override of the audience +key+, so the host's code holds
      # again, and returns its Entry. Raises ArgumentError for a key that is
      # no audience.
      def reset(key:)
        Audiences.override(key)&.destroy!
        entry(key)
      end
    end
  end
end
