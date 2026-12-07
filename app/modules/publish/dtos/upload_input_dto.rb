module WarpEngine
  module Publish
    # Validated input of <tt>POST /build/upload</tt>. +name+ and +version+ must
    # match NAME_FORMAT (and not be dots only), the name must not be a reserved
    # folder of the file container (WarpEngine::Catalog::ReleaseLayout.reserved), +file+
    # must be an uploaded file, and its file name must start with
    # <tt><name>-<version>.</tt> or <tt><name>-<version>-</tt>.
    class UploadInputDto
      include ActiveModel::Model

      # Characters allowed in a software name and a version: letters, digits,
      # dot, underscore and hyphen.
      NAME_FORMAT = /\A[A-Za-z0-9._-]+\z/

      # The software name, the version string, the uploaded file
      # (an ActionDispatch::Http::UploadedFile) and the optional expected SHA-256
      # hex digest.
      attr_accessor :name, :version, :file, :sha256

      validates :name, format: { with: WarpEngine::Publish::UploadInputDto::NAME_FORMAT }
      validates :version, format: { with: WarpEngine::Publish::UploadInputDto::NAME_FORMAT }
      validate :not_a_folder_name
      validate :file_present
      validate :filename_prefixed

      # Returns the base name of the uploaded file, or +nil+ when +file+ is not an
      # upload.
      def filename
        return nil unless file.respond_to?(:original_filename)

        File.basename(file.original_filename.to_s)
      end

      # Returns the validation errors joined into one sentence.
      def error_message = errors.full_messages.to_sentence

      private

      def not_a_folder_name
        errors.add(:name, "is a reserved folder") if WarpEngine::Catalog::ReleaseLayout.reserved?(name)
        %i[name version].each { |field| errors.add(field, "must not be dots only") if public_send(field).to_s.match?(/\A\.+\z/) }
      end

      def file_present
        return if file.respond_to?(:original_filename)

        errors.add(:file, "not provided")
      end

      def filename_prefixed
        return if filename.nil? || errors.include?(:name) || errors.include?(:version)
        return if filename.start_with?("#{name}-#{version}.", "#{name}-#{version}-")

        errors.add(:file, "name must be prefixed with #{name}-#{version}")
      end
    end
  end
end
