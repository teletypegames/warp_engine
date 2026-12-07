module WarpEngine
  module Catalog
    # Reads the software statuses (WarpEngine::Catalog::SoftwareStatus),
    # seeding WarpEngine::Catalog::SoftwareStatus::DEFAULTS into an empty table
    # first.
    #
    #   SoftwareStatusRepository.keys                 # => ["released", "demo", ...]
    #   SoftwareStatusRepository.default_visible_keys # => ["released", "demo", "archived"]
    class SoftwareStatusRepository < ApplicationRepository
      # Returns WarpEngine::Catalog::SoftwareStatus.
      def self.model = SoftwareStatus

      # Creates WarpEngine::Catalog::SoftwareStatus::DEFAULTS when the table is
      # empty; does nothing otherwise.
      def seed_defaults!
        return unless scope.none?

        SoftwareStatus::DEFAULTS.each { |attributes| scope.create!(attributes) }
      end

      # Seeds the defaults when needed and returns the relation of every status
      # in display order.
      def ensured
        seed_defaults!
        scope.ordered
      end

      # Returns every status key in display order.
      def keys = ensured.pluck(:key)

      # Returns the keys of the statuses listed by default, in display order.
      def default_visible_keys = ensured.where(default_visible: true).pluck(:key)
    end
  end
end
