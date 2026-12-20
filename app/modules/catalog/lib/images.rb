require "fileutils"

module WarpEngine
  module Catalog
    # The image library adapter. Software images live in a host model; the
    # adapter tells the engine how to find, list, upload and link them. The
    # default is HostModel; a host sets its own object with +image_adapter+.
    module Images
      # The optional adapter methods of a library the Admin API can manage.
      LIBRARY_METHODS = %i[library rename delete].freeze

      # The default image adapter: the host model named by +image_class_name+
      # (<tt>Image</tt>), served by the host at <tt>/api/image/:id</tt>.
      class HostModel
        # The path the host serves images under.
        URL_PREFIX = "/api/image".freeze

        # Returns the configured image class name.
        def model_name
          WarpEngine.config.image_class_name
        end

        # Returns the image model class. Raises NameError when it does not exist.
        def model
          model_name.to_s.constantize
        end

        # Returns <tt>/api/image/<image_id></tt>, or +nil+ for a blank id.
        def url_for(image_id)
          image_id.present? ? "#{URL_PREFIX}/#{image_id}" : nil
        end

        # Returns a new, unsaved image record built from the uploaded file.
        def build_from_upload(upload)
          model.new(file_upload: upload)
        end

        # Returns the label of +record+ in the admin: its original file name.
        def label_for(record)
          record.original_filename
        end

        # Returns +true+ when the file of +record+ exists on disk, or when the
        # record has no +file_path+.
        def available?(record)
          return true unless record.respond_to?(:file_path)

          File.exist?(record.file_path.to_s)
        end

        # Returns the path of the file of the image +image_id+, or +nil+ when
        # there is no such image or its file is missing.
        def file_path_for(image_id)
          record = image_id.present? ? model.find_by(id: image_id) : nil #: untyped
          path = record.respond_to?(:file_path) ? record.file_path.to_s : ""
          path.present? && File.file?(path) ? path : nil
        end

        # Returns <tt>[label, id]</tt> pairs of every image, by file name, for the admin picker.
        def select_options
          model.order(:original_filename).map { |record| [ label_for(record), record.id ] }
        end

        # Returns the images of the library by file name, those whose name
        # contains +search+ when it is given (the Admin API's +images+ list).
        def library(search = nil)
          scope = model.order(:original_filename)
          search.present? ? scope.where("original_filename LIKE ?", "%#{model.sanitize_sql_like(search.to_s.strip)}%") : scope
        end

        # Gives +record+ the label +name+ (its original file name); the file
        # on disk keeps its name. Does not save.
        def rename(record, name)
          record.original_filename = name
          record
        end

        # Deletes +record+ and its file. Returns +false+ when the host model
        # refuses (the image is still in use); its +errors+ say why.
        def delete(record)
          path = record.respond_to?(:file_path) ? record.file_path.to_s : ""
          return false unless record.destroy

          FileUtils.rm_f(path) if path.present?
          true
        end
      end

      class << self
        # Returns the configured image adapter; +nil+, +:host_model+ or
        # <tt>"host_model"</tt> give the shared HostModel instance.
        def adapter
          configured = WarpEngine.config.image_adapter

          case configured
          when nil, :host_model, "host_model" then host_model_adapter
          else configured
          end
        end

        # Returns +true+ when the adapter is a HostModel.
        def host_model? = adapter.is_a?(HostModel)

        # Returns the memoized HostModel instance.
        def host_model_adapter
          @host_model_adapter ||= HostModel.new
        end

        # Drops the memoized HostModel instance.
        def reset!
          @host_model_adapter = nil
        end

        # Delegates to the adapter's +model_name+.
        def model_name = adapter.model_name
        # Delegates to the adapter's +model+.
        def model = adapter.model
        # Delegates to the adapter's +url_for+.
        def url_for(image_id) = adapter.url_for(image_id)
        # Delegates to the adapter's +build_from_upload+.
        def build_from_upload(upload) = adapter.build_from_upload(upload)
        # Delegates to the adapter's +label_for+.
        def label_for(record) = adapter.label_for(record)
        # Delegates to the adapter's +available?+.
        def available?(record) = adapter.available?(record)
        # Delegates to the adapter's +file_path_for+; +nil+ when the adapter
        # has none (its images are only served from #url_for).
        def file_path_for(image_id)
          current = adapter #: Object & _Adapter & _FilePaths
          current.respond_to?(:file_path_for) ? current.file_path_for(image_id) : nil
        end
        # Delegates to the adapter's +select_options+.
        def select_options = adapter.select_options

        # Whether the adapter manages its library (#library, #rename and
        # #delete): the Admin API's +images+ resource needs it.
        def library? = LIBRARY_METHODS.all? { |name| adapter.respond_to?(name) }

        # Delegates to the adapter's +library+.
        def library(search = nil) = library_adapter.library(search)
        # Delegates to the adapter's +rename+.
        def rename(record, name) = library_adapter.rename(record, name)
        # Delegates to the adapter's +delete+.
        def delete(record) = library_adapter.delete(record)

        private

        def library_adapter = adapter #: Object & _Adapter & _Library
      end
    end
  end
end
