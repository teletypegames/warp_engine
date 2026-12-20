module WarpEngine
  module Feeds
    class Indie2go
      # A picture of the catalog as a partner store takes it: PNG, JPEG or
      # WebP go as they are, a GIF goes as a PNG of its first frame
      # (transparency and interlacing kept), anything else is refused. A PNG
      # or GIF smaller than the store's +min_size+ is scaled up by the
      # smallest whole number that fits, pixel for pixel (pixel art stays sharp).
      #
      #   Picture.open(path, min_size: [ 320, 180 ]) { |file, content_type| client.image(params, file, content_type) }
      class Picture
        # The content types a partner store takes.
        TYPES = %w[image/png image/jpeg image/webp].freeze

        # Yields the path of the picture to send and its content type: +path+
        # itself when it is one of TYPES and large enough (+min_size+,
        # <tt>[width, height]</tt> or +nil+), else a PNG made from it (a GIF's
        # first frame, scaled up when small) in a temporary file removed
        # afterwards. Returns what the block returns. Raises Client::Failure
        # for another type, a broken GIF or a JPEG or WebP below +min_size+.
        def self.open(path, min_size: nil, &block)
          type = Storage.mime_for(path).to_s
          case type
          when "image/gif" then return write(new(File.binread(path)).png, min_size, &block)
          when "image/png"
            image = ChunkyPNG::Image.from_file(path)
            return yield(path, type) if factor(image, min_size) == 1

            return write(image, min_size, &block)
          when *TYPES then return yield(path, type)
          end
          raise Client::Failure, "#{File.basename(path)}: #{type} is not taken (only #{TYPES.join(', ')})"
        end

        # Returns the smallest whole number that scales +image+ (a
        # ChunkyPNG::Image) to at least +min_size+ (<tt>[width, height]</tt>,
        # or +nil+ for 1).
        def self.factor(image, min_size)
          return 1 if min_size.nil?

          [ 1, (min_size[0].to_f / image.width).ceil, (min_size[1].to_f / image.height).ceil ].max
        end

        # Writes +image+ scaled by #factor to a temporary PNG and yields its
        # path and <tt>image/png</tt>. Returns what the block returns.
        def self.write(image, min_size)
          scale = factor(image, min_size)
          image = image.resample_nearest_neighbor(image.width * scale, image.height * scale) if scale > 1
          Tempfile.create([ "partner-picture", ".png" ], binmode: true) do |file|
            image.write(file)
            file.flush
            yield(file.path, "image/png")
          end
        end

        # [data] the bytes of a GIF
        def initialize(data)
          @data = data.b
        end

        # Returns the first frame of the GIF on its logical screen as a
        # ChunkyPNG::Image (transparent where the frame leaves it). Raises
        # Client::Failure when the bytes are not a GIF it can read.
        def png
          raise Client::Failure, "not a GIF" unless @data.start_with?("GIF87a", "GIF89a")

          width, height, flags = @data.unpack("@6vvC") #: [Integer, Integer, Integer]
          pos = 13
          colors = nil #: Array[Integer]?
          colors, pos = palette(pos, flags) if flags.anybits?(0x80)
          transparent = nil #: Integer?
          loop do
            case byte(pos)
            when 0x21
              transparent = transparency(pos + 2) if byte(pos + 1) == 0xF9
              pos = skip_blocks(pos + 2)
            when 0x2C then return frame(pos, width, height, colors, transparent)
            else raise Client::Failure, "a broken GIF"
            end
          end
        end

        private

        def byte(pos) = @data.getbyte(pos) || raise(Client::Failure, "a truncated GIF")

        def palette(pos, flags)
          size = 2 << (flags & 7)
          colors = Array.new(size) { |index| ChunkyPNG::Color.rgb(byte(pos + (index * 3)), byte(pos + (index * 3) + 1), byte(pos + (index * 3) + 2)) }
          [ colors, pos + (size * 3) ]
        end

        def transparency(pos)
          return nil unless byte(pos) == 4 && byte(pos + 1).anybits?(1)

          byte(pos + 4)
        end

        def skip_blocks(pos)
          pos += byte(pos) + 1 until byte(pos).zero?
          pos + 1
        end

        def frame(pos, width, height, colors, transparent)
          left, top, frame_width, frame_height, flags = @data.unpack("@#{pos + 1}vvvvC") #: [Integer, Integer, Integer, Integer, Integer]
          pos += 10
          colors, pos = palette(pos, flags) if flags.anybits?(0x80)
          raise Client::Failure, "a GIF without colours" if colors.nil?

          indices = decode(pos, frame_width * frame_height)
          image = ChunkyPNG::Image.new(width, height, ChunkyPNG::Color::TRANSPARENT)
          rows(frame_height, flags.anybits?(0x40)).each_with_index do |y, row|
            frame_width.times do |x|
              index = indices[(row * frame_width) + x]
              next if index.nil? || index == transparent || colors[index].nil?

              image[left + x, top + y] = colors[index] if left + x < width && top + y < height
            end
          end
          image
        end

        def rows(height, interlaced)
          return (0...height).to_a unless interlaced

          [ [ 0, 8 ], [ 4, 8 ], [ 2, 4 ], [ 1, 2 ] ].flat_map do |start, step|
            (start...height).step(step).to_a #: Array[Integer]
          end
        end

        def decode(pos, count)
          minimum = byte(pos)
          bytes = sub_blocks(pos + 1)
          clear = 1 << minimum
          table = initial_table(clear)
          size = minimum + 1
          output = [] #: Array[Integer]
          previous = nil #: Array[Integer]?
          bit = 0
          while bit + size <= bytes.bytesize * 8 && output.size < count
            code = read_code(bytes, bit, size)
            bit += size
            if code == clear
              table = initial_table(clear)
              size = minimum + 1
              previous = nil
              next
            end
            break if code == clear + 1

            entry = code < table.size ? table[code] : previous && (previous + [ previous[0] ])
            raise Client::Failure, "a broken GIF" if entry.nil?

            output.concat(entry)
            table << (previous + [ entry[0] ]) if previous && table.size < 4096
            size += 1 if table.size == (1 << size) && size < 12
            previous = entry
          end
          output
        end

        def initial_table(clear) = Array.new(clear) { |index| [ index ] } + [ nil, nil ]

        def read_code(bytes, bit, size)
          code = 0
          size.times do |offset|
            position = bit + offset
            value = bytes.getbyte(position >> 3) #: Integer
            code |= ((value >> (position & 7)) & 1) << offset
          end
          code
        end

        def sub_blocks(pos)
          out = +""
          until (length = byte(pos)).zero?
            block = @data.byteslice(pos + 1, length) #: String
            out << block
            pos += length + 1
          end
          out
        end
      end
    end
  end
end
