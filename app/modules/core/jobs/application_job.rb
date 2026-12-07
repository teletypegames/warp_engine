module WarpEngine
  # Base class of the engine's jobs. Retries a job three times, 30 seconds
  # apart, on WarpEngine::Ci::ConnectionError, and discards it (logging the
  # error) on WarpEngine::Ci::ApiError or WarpEngine::Ci::NotConfigured.
  class ApplicationJob < ActiveJob::Base
    retry_on Ci::ConnectionError, wait: 30.seconds, attempts: 3
    discard_on Ci::ApiError, Ci::NotConfigured do |job, error|
      Rails.logger.error("[#{job.class.name}] discarded: #{error.message}")
    end
  end
end
