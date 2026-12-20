module WarpEngine
  module Publish
    # The files a CI uploaded for one release: the software +name+, the
    # +version+ and the +root+ folder they are in (the release's folder,
    # WarpEngine::Catalog::ReleaseLayout).
    class Upload < ::Data.define(:name, :version, :root)
      # Returns <tt>name-version</tt>, the prefix of every uploaded file.
      def versioned = "#{name}-#{version}"

      # Returns the absolute path of +file+ in the release's folder.
      def path(file) = File.join(root, file)
    end
  end
end
