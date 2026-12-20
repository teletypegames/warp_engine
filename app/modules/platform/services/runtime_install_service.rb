require "digest"
require "fileutils"
require "net/http"

module WarpEngine
  class Platform
    # Installs a downloaded WarpEngine::Platform::Runtime into the file container: fetches
    # the base files and the components of a version from its pinned source,
    # checks every file against the SHA-256 the runtime's checksum list gives,
    # writes it under <tt>_runtimes/<name>-<version>/</tt> and records the
    # WarpEngine::Platform::RuntimeVersion with its components, with the runtime's licence
    # notice beside them (#notice!). A file already there with
    # the right digest is kept; existing files are never changed, so installing
    # again only adds what is missing.
    class RuntimeInstallService
      # Raised when a runtime cannot be installed: it is not a downloaded one,
      # the version or a component is unknown, a download fails or its digest
      # does not match.
      class Error < WarpEngine::Error; end

      # What an install did (or, on a dry run, would do).
      #
      # [runtime_version] the WarpEngine::Platform::RuntimeVersion (+nil+ on a dry run)
      # [name]            the runtime name
      # [version]         the version installed
      # [fetched]         the files downloaded (to be downloaded)
      # [kept]            the files already in place
      # [components]      the components installed, a Hash of kind to keys
      # [dry_run]         +true+ when nothing was written
      class Result < ::Data.define(:runtime_version, :name, :version, :fetched, :kept, :components, :dry_run); end

      # The fetcher used when none is given: a GET that follows up to five
      # redirects and returns the body; raises Error on any other answer.
      HTTP_FETCHER = lambda do |url, redirects = 5|
        uri = URI(url)
        host = uri.host #: String
        response = Net::HTTP.start(host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 15, read_timeout: 120) do |http|
          http.request(Net::HTTP::Get.new(uri))
        end
        case response
        when Net::HTTPSuccess then response.body
        when Net::HTTPRedirection
          raise Error, "too many redirects for #{url}" if redirects.zero?

          location = response["location"] #: String
          HTTP_FETCHER.call(URI.join(url, location).to_s, redirects - 1)
        else raise Error, "GET #{url}: #{response.code}"
        end
      end

      # [fetcher] a callable taking a URL and returning its body (default
      #           HTTP_FETCHER; the specs pass their own)
      def initialize(fetcher: HTTP_FETCHER)
        @fetcher = fetcher
      end

      # Installs the runtime +name+.
      #
      # [version]    the version (default: WarpEngine::Platform::Runtime#chosen_version)
      # [components] the components, a Hash of kind to keys (default: what the
      #              platforms' bindings need, WarpEngine::Platform::Runtime#required_components,
      #              plus what the version already has)
      # [dry_run]    only report what would be fetched
      #
      # Returns a Result. Raises Error (see there) and ArgumentError for an
      # unknown runtime. Writes the files and the records.
      def install(name:, version: nil, components: nil, dry_run: false)
        runtime = Runtime.find!(name)
        definition = runtime.definition
        raise Error, "#{name} is uploaded by a build, not downloaded" unless definition.download?

        version = (version || runtime.chosen_version).to_s
        spec = definition.versions[version] || raise(Error, "#{name} has no version #{version}")
        record = RuntimeVersionRepository.find_by(name: name, version: version)
        wanted = merge_components(components || runtime.required_components, record)
        files = definition.base_files(version) + component_files(definition, spec, wanted)

        directory = Runtime.directory(name, version)
        root = Pathname.new(WarpEngine.config.file_container_path).join(directory)
        fetched, kept = files.uniq.partition { |file| digest_of(root.join(file)) != spec.checksums.fetch(file) }
        return Result.new(nil, name, version, fetched, kept, wanted, true) if dry_run

        fetched.each { |file| fetch(spec, file, root.join(file)) }
        record = notice!(save(record, name, version, directory, root, spec.checksums.slice(*files), wanted))
        Result.new(record, name, version, fetched, kept, wanted, false)
      end

      # Writes the runtime's licence notice into the folder of
      # +runtime_version+ (a WarpEngine::Platform::RuntimeVersion) as
      # WarpEngine::Platform::Runtime::NOTICE, when it is missing or differs, and records
      # its digest. Returns +runtime_version+; a runtime without a notice, or one
      # no longer defined, is left as it is.
      def notice!(runtime_version)
        source = runtime_version.runtime&.definition&.notice
        return runtime_version if source.nil?

        digest = Digest::SHA256.file(source).hexdigest
        target = Pathname.new(WarpEngine.config.file_container_path).join(runtime_version.path, Runtime::NOTICE)
        Files.atomic(target.to_s) { |temporary| FileUtils.cp(source, temporary) } unless digest_of(target) == digest
        return runtime_version if runtime_version.file_digests[Runtime::NOTICE] == digest

        files = runtime_version.file_digests.merge(Runtime::NOTICE => digest)
        root = target.dirname
        runtime_version.update!(files: files, size_bytes: files.keys.sum { |file| File.file?(root.join(file)) ? File.size(root.join(file)) : 0 })
        runtime_version
      end

      # Returns the components a <tt>COMPONENTS=core:vice_x64,core:puae</tt>
      # value asks for, as a Hash of kind to keys; empty for a blank +text+.
      def self.parse_components(text)
        components = {} #: Hash[String, Array[String]]
        text.to_s.split(",").each_with_object(components) do |pair, all|
          kind, key = pair.split(":", 2).map { |part| part.to_s.strip }
          (all[kind] ||= []) << key if kind.present? && key.present?
        end
      end

      # Installs the downloaded runtimes, or only +names+ (see #install);
      # +components+ (kind to keys, #parse_components) are added to what each
      # runtime requires. Without +names+ and outside a dry run it then
      # writes the licence notice of every installed version (#notice!).
      # Returns a Result per runtime. Raises as #install does.
      def install_all(names: nil, version: nil, components: {}, dry_run: false)
        every = names.nil?
        names ||= Runtime.all.select(&:download?).map(&:name)
        results = names.map do |name|
          runtime = Runtime.find!(name)
          wanted = components.presence && runtime.required_components.merge(components) { |_kind, required, extra| required | extra }
          install(name: name, version: version, components: wanted, dry_run: dry_run)
        end
        RuntimeVersionRepository.installed.each { |runtime_version| notice!(runtime_version) } if every && !dry_run
        results
      end

      # Returns the files of every installed version that are missing or
      # whose SHA-256 differs (#verify), as paths under the file container.
      def verify_all
        RuntimeVersionRepository.installed.flat_map do |runtime_version|
          verify(runtime_version).map { |file| "#{runtime_version.path}/#{file}" }
        end
      end

      # Returns the files of the WarpEngine::Platform::RuntimeVersion +runtime_version+
      # that are missing or whose SHA-256 differs from the recorded one, as an
      # Array of relative paths; empty when every file is intact. Reads every
      # file.
      def verify(runtime_version)
        root = Pathname.new(WarpEngine.config.file_container_path).join(runtime_version.path)
        runtime_version.file_digests.reject { |file, digest| digest_of(root.join(file)) == digest }.keys
      end

      private

      def merge_components(wanted, record)
        merged = wanted.to_h.transform_keys(&:to_s).transform_values { |keys| Array(keys).map(&:to_s) }
        record&.runtime_components&.each do |component|
          merged[component.kind] = (merged[component.kind] || []) | [ component.key ]
        end
        merged
      end

      def component_files(definition, spec, wanted)
        wanted.flat_map do |kind, keys|
          component = definition.components[kind] || raise(Error, "#{definition.name} has no #{kind} components")
          keys.flat_map do |key|
            files = component.files(key, spec.checksums)
            raise Error, "#{definition.name} #{spec.version} has no #{kind} #{key}" if files.empty?

            files
          end
        end
      end

      def digest_of(path) = File.file?(path) ? Digest::SHA256.file(path.to_s).hexdigest : nil

      def fetch(spec, file, target)
        body = @fetcher.call("#{spec.source}#{file}")
        digest = Digest::SHA256.hexdigest(body)
        raise Error, "#{file}: SHA-256 #{digest} differs from #{spec.checksums.fetch(file)}" unless digest == spec.checksums.fetch(file)

        FileUtils.mkdir_p(target.dirname)
        Files.atomic(target.to_s) { |temporary| File.binwrite(temporary, body) }
      end

      def save(record, name, version, directory, root, digests, wanted)
        ActiveRecord::Base.transaction do
          saved = record || RuntimeVersion.new(name: name, version: version)
          saved.update!(source: "download", path: directory, deleted_at: nil,
                        files: saved.file_digests.merge(digests),
                        size_bytes: saved.file_digests.merge(digests).keys.sum { |file| File.size(root.join(file)) })
          wanted.each do |kind, keys|
            keys.each { |key| saved.runtime_components.find_or_create_by!(kind: kind, key: key) }
          end
          saved
        end
      end
    end
  end
end
