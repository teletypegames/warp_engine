module WarpEngine
  module Catalog
    # Admin API view of a WarpEngine::Catalog::Software: id, name, title, author,
    # descriptions, license, platform, status, category, highlighted flag,
    # directory name, the disabled kinds, owner, the fork switch and parent, and timestamps.
    class SoftwareAdminSerializer < Blueprinter::Base
      identifier :id
      fields :name, :title, :author, :desc, :story, :license, :platform, :app, :status, :category, :highlighted
      field :directory_name, name: :directoryName
      field :disabled_kinds, name: :disabledKinds
      field :owner_type, name: :ownerType
      field :owner_id,   name: :ownerId
      field :forks_allowed,   name: :forksAllowed
      field :fork_of_engine,  name: :forkOfEngine
      field :fork_of_name,    name: :forkOfName
      field :fork_of_version, name: :forkOfVersion
      field :fork_of_repo,    name: :forkOfRepo
      include WarpEngine::Admin::Timestamps
    end
  end
end
