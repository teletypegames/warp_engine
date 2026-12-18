module WarpEngine
  module Catalog
    # Admin API view of an image of the host's library (WarpEngine::Catalog::Images):
    # id, name (its label), content type, URL, whether its file is there, how
    # many softwares show it, and timestamps.
    class ImageAdminSerializer < Blueprinter::Base
      identifier :id
      field(:name) { |image| Images.label_for(image) }
      field(:contentType) { |image| image.try(:content_type) }
      field(:url) { |image| Images.url_for(image.id) }
      field(:available) { |image| Images.available?(image) }
      field(:softwares) { |image| SoftwareImageRepository.count_for_image(image.id) }
      include Admin::Timestamps
    end
  end
end
