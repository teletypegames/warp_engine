module WarpEngine
  module Ci
    # Admin API view of a WarpEngine::Ci::Repository: id, CI repository id, owner,
    # name and full name, platform, active flag, software id, last run status
    # and time, and timestamps.
    class RepositoryAdminSerializer < Blueprinter::Base
      identifier :id
      field(:repoId) { |repository| repository.remote_repo_id }
      field :repo_owner, name: :repoOwner
      field :repo_name,  name: :repoName
      field(:fullName) { |repository| repository.full_name }
      fields :platform, :active
      field :software_id,          name: :softwareId
      field :last_pipeline_status, name: :lastPipelineStatus
      field :last_pipeline_at,     name: :lastPipelineAt
      include WarpEngine::Admin::Timestamps
    end
  end
end
