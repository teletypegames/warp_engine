module WarpEngine
  module Catalog
    # Serves the file container under <tt>/file/</tt>: a file through the access
    # policy (an installed runtime's file, under <tt>_runtimes/</tt>, without it),
    # a directory as its <tt>index.html</tt> page.
    class FileService
      include Access::PolicyGuard

      # Answers +path+ (relative to the storage) for +subject+ (+nil+ when
      # anonymous).
      #
      # Returns a WarpEngine::Catalog::FileResultDto: an <tt>:index</tt> result naming
      # <tt>dir/index.html</tt> for a directory that has one (the controller
      # turns it into a URL), the file (a local path or a storage redirect) for a
      # file, a <tt>:moved</tt> result for a path of the flat layout before 3.4
      # that is now in a release's folder
      # (WarpEngine::Catalog::ReleaseLayoutService#relocate), not found otherwise.
      # Raises WarpEngine::AccessDenied when the access policy refuses the file.
      def show(path:, subject: nil)
        relative = path.to_s

        if storage.directory?(relative)
          index = File.join(relative.chomp("/"), "index.html")
          return FileResultDto.not_found unless storage.file?(index)

          return FileResultDto.index(index)
        end

        unless storage.file?(relative)
          moved = ReleaseLayoutService.new.relocate(relative)
          return moved ? FileResultDto.moved(moved) : FileResultDto.not_found
        end

        authorize!(relative, subject)

        to_result(storage.locate(relative, filename: File.basename(relative)))
      end

      private

      def authorize!(relative, subject)
        return Access::Grant::OPEN if Access::Policy.open? || runtime_file?(relative)

        authorize_download!(asset: ReleaseAssetRepository.for_relative_path(relative), subject: subject)
      end

      def storage
        WarpEngine.storage
      end

      def runtime_file?(relative) = relative.start_with?("#{Platform::Runtime::ROOT}/")

      def to_result(location)
        url = location.url #: String
        path = location.path #: String
        location.redirect? ? FileResultDto.redirect(url) : FileResultDto.file(path)
      end
    end
  end
end
