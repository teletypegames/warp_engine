require "zip"
require "digest"

module WarpEngine
  module Feeds
    class Indie2go
      # The web build of a release as a partner store takes it: one ZIP with
      # an +index.html+ at its root. A platform the feed sends as +html+ has
      # it already (the release's <tt>.html.zip</tt>); one sent as
      # +runtime_bundle+ (a TIC-80 cart, say) gets it put together here: the
      # runtime's files under +runtime/+, the payload under +game/+ and the
      # runtime's page filled in with those relative paths, written with a
      # leading <tt>./</tt> because the page imports the runtime as a module
      # and a bare <tt>runtime/x.js</tt> is not a path to the browser
      # (WarpEngine::Platform::Runtime::Template).
      class Artifact
        # The feed (WarpEngine::Feeds::Indie2go) and the
        # WarpEngine::Catalog::Release the artifact is of.
        attr_reader :feed, :release

        # [feed]    the partner store feed
        # [release] the release to send
        def initialize(feed, release)
          @feed = feed
          @release = release
        end

        # Returns +true+ when the release has what the build is made of.
        def available?
          case bundle
          when "html" then !html_source.nil?
          when "runtime_bundle" then !play_page.nil?
          else false
          end
        end

        # Writes the ZIP to a temporary file and yields its path; the file is
        # removed afterwards. Returns what the block returns. Raises
        # WarpEngine::Error when the release has no web build.
        def open
          raise Error, "#{release.software.name} #{release.version} has no web build" unless available?

          Tempfile.create([ "#{release.software.name}-#{release.version}", ".zip" ], binmode: true) do |file|
            file.close
            write(file.path)
            yield file.path
          end
        end

        private

        def bundle = feed.bundle_of(release.software)

        def html_asset = release.release_assets.find { |asset| asset.kind == "html" && asset.deleted_at.nil? }

        def html_source
          path = html_asset&.path.to_s.chomp("/")
          return nil if path.empty?
          return path if File.file?(path)
          return path if File.directory?(path) && File.file?(File.join(path, "index.html"))

          beside = File.join(File.dirname(path), "#{release.software.name}-#{release.version}.html.zip")
          File.file?(beside) ? beside : nil
        end

        def play_page
          @play_page ||= Platform::PlayService.new.page(name: release.software.name, version: release.version, authorize: false)
        rescue Platform::PlayService::NotFound
          nil
        end

        def write(target)
          return write_bundle(target) if bundle == "runtime_bundle"

          source = html_source #: String
          File.directory?(source) ? zip_tree(target, source => "") : FileUtils.cp(source, target)
        end

        def write_bundle(target)
          page = play_page #: Platform::PlayService::Page
          payload = page.payload.path.to_s
          runtime = Storage.local_adapter.absolute_path(page.runtime_version.path).to_s
          Zip::File.open(target, create: true) do |zip| # steep:ignore ArgumentTypeMismatch
            add_tree(zip, runtime, "runtime/")
            zip.add("game/#{File.basename(payload)}", payload)
            zip.get_output_stream("index.html") { |out| out.write(index_html(page, File.basename(payload))) } # steep:ignore NoMethod
          end
        end

        def index_html(page, payload_name)
          values = { "title" => page.software.title.presence || page.software.name, "name" => page.software.name,
                     "version" => page.release.version, "payload_url" => "./game/#{payload_name}", "runtime_url" => "./runtime/",
                     "isolated" => page.isolated?, "params" => page.params,
                     "start" => page.release.web_options.to_h["start"], "category" => page.software.category }
          Platform::Runtime::Template.render(page.template, values)
        end

        def zip_tree(target, trees)
          Zip::File.open(target, create: true) { |zip| trees.each { |dir, prefix| add_tree(zip, dir, prefix) } } # steep:ignore ArgumentTypeMismatch
        end

        def add_tree(zip, dir, prefix)
          Dir.glob("**/*", base: dir).sort.each do |relative|
            full = File.join(dir, relative)
            zip.add("#{prefix}#{relative}", full) if File.file?(full)
          end
        end
      end
    end
  end
end
