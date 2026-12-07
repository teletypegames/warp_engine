module WarpEngine
  module Local
    # Reads and writes the long tasks on the local providers
    # (WarpEngine::Local::Task).
    #
    #   TaskRepository.create!(kind: "enable", target: "gitea")
    #   TaskRepository.find_queued(id)
    class TaskRepository < ApplicationRepository
      # Returns WarpEngine::Local::Task.
      def self.model = Task

      # Returns the +queued+ task +id+, or +nil+ when it is gone or no
      # longer queued.
      def find_queued(id) = scope.find_by(id: id, state: "queued")
    end
  end
end
