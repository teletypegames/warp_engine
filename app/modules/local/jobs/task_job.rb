module WarpEngine
  module Local
    # Background job that runs one WarpEngine::Local::Task through
    # WarpEngine::Local::ProviderService#run (pulling images and starting
    # containers can take minutes). A failure ends in the task, not in a retry.
    class TaskJob < ApplicationJob
      queue_as :default

      # Runs the queued WarpEngine::Local::Task +task_id+; one that is
      # gone or not queued is left alone.
      def perform(task_id)
        task = WarpEngine::Local::Task.find_by(id: task_id, state: "queued")
        WarpEngine::Local::ProviderService.new.run(task) if task
      end
    end
  end
end
