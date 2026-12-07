module WarpEngine
  module Ci
    # Background job that mirrors the CI server's repositories into
    # WarpEngine::Ci::Repository records.
    class RepositorySyncJob < ApplicationJob
      queue_as :default

      # Runs WarpEngine::Ci::RepositorySyncService#sync_all: creates and updates a
      # record for every CI repository and deactivates the ones that are gone.
      def perform
        WarpEngine::Ci::RepositorySyncService.new.sync_all
      end
    end
  end
end
