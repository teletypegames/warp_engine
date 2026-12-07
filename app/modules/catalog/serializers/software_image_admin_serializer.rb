module WarpEngine
  module Catalog
    # Admin API view of a WarpEngine::Catalog::SoftwareImage: id, software and image ids,
    # default flag, position, origin (+local+ or +sync+), the image URL and timestamps.
    class SoftwareImageAdminSerializer < Blueprinter::Base
      identifier :id
      field :software_id, name: :softwareId
      field :image_id,    name: :imageId
      field :is_default,  name: :isDefault
      field :position
      field :origin
      field(:url) { |image| WarpEngine::Catalog::Images.url_for(image.image_id) }
      include WarpEngine::Admin::Timestamps
    end
  end
end
