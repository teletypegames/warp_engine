module WarpEngine
  module Catalog
    # Reads and writes the admin's audience overrides
    # (WarpEngine::Catalog::AudienceRule).
    #
    #   AudienceRuleRepository.find_by_key("public")
    class AudienceRuleRepository < ApplicationRepository
      # Returns WarpEngine::Catalog::AudienceRule.
      def self.model = AudienceRule

      # Returns the override of the audience +key+, or +nil+.
      def find_by_key(key) = scope.find_by(key: key.to_s)

      # Returns the override of the audience +key+, a new unsaved one when
      # there is none.
      def find_or_initialize(key) = scope.find_or_initialize_by(key: key.to_s)
    end
  end
end
