module WarpEngine
  module Catalog
    # Catalog view of a WarpEngine::Catalog::PlatformLink: name and URL.
    class PlatformLinkSerializer < Blueprinter::Base
      field :name
      field :url
    end
  end
end
