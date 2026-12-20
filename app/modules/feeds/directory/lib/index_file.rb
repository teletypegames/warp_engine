module WarpEngine
  module Feeds
    class Directory < Base
      # The <tt>INDEX.TXT</tt> of a directory folder: reads the entries a previous
      # sync wrote and writes the new list in one rename.
      class IndexFile
        # The name of the index file in every directory folder.
        NAME = "INDEX.TXT".freeze
        # The first line of the index: the format version and the field names.
        # Version 2 added the last two fields, so a version 1 reader that stops
        # after the description still reads the rest of the line right. The
        # <tt>#SHELF</tt> token keeps its old name on purpose: it is part of the
        # file format the clients (WE64, WEDOS, the FTP tests) read, so renaming
        # the directory feed did not change it.
        HEADER = "#SHELF 3 file|version|size|crc32|title|author|description|category|preview|tags".freeze

        # The absolute path of the index file.
        attr_reader :path

        # [directory] the absolute path of the directory folder
        def initialize(directory)
          @path = File.join(directory, NAME)
        end

        # Returns the current text of the index, or +nil+ when there is none.
        def text = File.file?(path) ? File.read(path) : nil

        # Returns the entries of the current index as
        # <tt>{ file => { version:, size:, crc32: } }</tt>; empty without an index.
        def entries
          index = {} #: Hash[String, index_entry]
          (text || "").each_line do |line|
            next if line.start_with?("#")

            file, version, size, crc32 = line.chomp.split("|", 5)
            next if file.blank?

            index[file] = { version: version, size: size.to_i, crc32: crc32 }
          end
          index
        end

        # Returns the index text of +entries+ (objects answering +line+): the
        # HEADER and one line each.
        def render(entries) = ([ HEADER ] + entries.map(&:line)).join("\n") + "\n"

        # Returns +true+ when #render of +entries+ differs from the current text.
        def changed?(entries) = render(entries) != text

        # Writes the index of +entries+ through WarpEngine::Files.atomic when it
        # changed. Returns whether it wrote.
        def write(entries)
          rendered = render(entries)
          return false if rendered == text

          Files.atomic(path) { |temporary| File.write(temporary, rendered) }
          true
        end
      end
    end
  end
end
