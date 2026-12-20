require "fileutils"

module WarpEngine
  module Catalog
    # Moves the file container from the flat layout before 3.4 to the folder of
    # every release (WarpEngine::Catalog::ReleaseLayout) with #restructure, and finds
    # where an old flat path went with #relocate, so the old URLs still lead to
    # the file.
    class ReleaseLayoutService
      # What #restructure did (or would do): +lines+ to print, one per entry of
      # the root, and +count+, the entries moved (to be moved).
      class Report < ::Data.define(:lines, :count)
      end

      # Moves every root entry of the file container that belongs to a release
      # (deleted ones too) into that release's folder: a file keeps its name, an
      # unpacked folder gets its kind's (WarpEngine::Catalog::ReleaseLayout.legacy_parts).
      # An entry belongs to the release whose <tt>name-version</tt> it starts
      # with, or to the release of an asset in the root whose name it starts
      # the same way (a renamed software's files).
      # The paths of the WarpEngine::Catalog::ReleaseAsset and WarpEngine::Catalog::Download
      # records follow, then the feeds are refreshed. The reserved folders
      # (WarpEngine::Catalog::ReleaseLayout.reserved), the software folders and the
      # hidden entries stay; an entry no release owns, or whose target exists,
      # is reported and left alone. Returns a Report.
      def restructure(dry_run: true)
        lines = [] #: Array[String]
        count = 0
        skipped = ReleaseLayout.reserved + software_names
        root.children.sort.each do |path|
          entry = path.basename.to_s
          next if entry.start_with?(".") || skipped.include?(entry)

          parts = ReleaseLayout.legacy_parts(entry, owners)
          if parts.nil?
            lines << "#{entry}: left, no release owns it"
            next
          end

          name, version, new_name = parts

          target = File.join(ReleaseLayout.directory(name, version), new_name)
          if root.join(target).exist?
            lines << "#{entry}: left, #{target} exists"
            next
          end

          count += 1
          lines << "#{entry} -> #{target}"
          move(entry, target) unless dry_run
        end
        Feeds.refresh if !dry_run && count.positive?
        Report.new(lines, count)
      end

      # Returns where the flat-layout path +relative+ (relative to the file
      # container, e.g. <tt>game-1.0.prg</tt> or <tt>game-1.0/index.html</tt>)
      # is now, or +nil+ when it names no release's file or the file is not
      # there. A file a renamed software's release still names after the old
      # name is found by its asset record.
      def relocate(relative)
        entry, rest = relative.to_s.delete_prefix("/").split("/", 2)
        return nil if entry.blank?

        target = by_release(entry, rest) || by_asset(entry, rest)
        storage = WarpEngine.storage
        target && (storage.file?(target) || storage.directory?(target)) ? target : nil
      end

      private

      def root = Pathname.new(WarpEngine.config.file_container_path.to_s)

      def software_names = SoftwareRepository.names

      def owners
        @owners ||= ReleaseLayout.owners(release_pairs(ReleaseRepository.all), root_assets)
      end

      def release_pairs(scope)
        scope.joins(:software).where.not(version: nil).pluck("softwares.name", :version) #: Array[[String, String]]
      end

      def root_assets
        prefix = "#{root.to_s.chomp('/')}/"
        found = {} #: Hash[String, [String, String]]
        ReleaseAssetRepository.under(prefix).includes(release: :software).each do |asset|
          entry = asset.path.to_s.delete_prefix(prefix).chomp("/")
          next if entry.include?("/") || asset.release&.software&.name.blank? || asset.release.version.blank?

          pair = [ asset.release.software.name, asset.release.version ] #: [String, String]
          found[entry] = pair
        end
        found
      end

      def by_release(entry, rest)
        return nil unless entry.include?("-")

        names = software_names.select { |name| entry.start_with?("#{name}-") }
        pairs = release_pairs(ReleaseRepository.of_software_named(names))
        parts = ReleaseLayout.legacy_parts(entry, ReleaseLayout.owners(pairs))
        return nil if parts.nil?

        name, version, new_name = parts
        segments = [ ReleaseLayout.directory(name, version), new_name, rest ].compact_blank #: Array[String]
        File.join(*segments)
      end

      def by_asset(entry, rest)
        asset = ReleaseAssetRepository.ending_in(entry)
        return nil if asset.nil?

        relative = asset.path.to_s.delete_prefix("#{root.to_s.chomp('/')}/")
        segments = [ relative, rest ].compact_blank #: Array[String]
        File.join(*segments)
      end

      def move(entry, target)
        from = root.join(entry)
        to = root.join(target)
        FileUtils.mkdir_p(to.dirname)
        File.rename(from, to)
        begin
          ActiveRecord::Base.transaction { repoint(entry, target) }
        rescue StandardError
          File.rename(to, from)
          raise
        end
      end

      def repoint(entry, target)
        from = root.join(entry).to_s
        to = root.join(target).to_s
        ReleaseAssetRepository.move_path(from, to)
        DownloadRepository.move_file_path(entry, target)
      end
    end
  end
end
