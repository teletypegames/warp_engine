module WarpEngine
  module Catalog
    # Admin API view of a WarpEngine::Catalog::SoftwareSource: id, software id, URL,
    # ref, the source check (+public+, +verifiedAt+, +verifyError+) and
    # timestamps.
    class SoftwareSourceAdminSerializer < Blueprinter::Base
      identifier :id
      field :software_id, name: :softwareId
      fields :url, :ref, :public
      field :verified_at, name: :verifiedAt
      field :verify_error, name: :verifyError
      include WarpEngine::Admin::Timestamps
    end
  end
end
