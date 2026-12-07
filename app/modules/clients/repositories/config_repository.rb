module WarpEngine
  module Clients
    # Reads and writes the WarpEngine::Clients::Config records, what the host
    # set for each store engine it serves.
    #
    #   ConfigRepository.for_client(:batocera).name
    class ConfigRepository < ApplicationRepository
      # Returns WarpEngine::Clients::Config.
      def self.model = Config

      # Returns the record of the store engine +client+ (a WarpEngine::Clients
      # key), or a new unsaved one.
      def for_client(client) = scope.find_or_initialize_by(client: client.to_s)

      # Returns every record as a relation.
      def listing = scope
    end
  end
end
