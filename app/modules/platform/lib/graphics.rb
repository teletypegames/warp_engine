module WarpEngine
  class Platform
    # One palette of a graphics profile: its +key+, the +label+ a picker
    # shows, whether it is +fixed+ (the hardware's colors, not editable) and
    # its +colors+ as <tt>rrggbb</tt> strings, without the transparent entry
    # (WarpEngine Paint puts that before them as index 0).
    class GraphicsPalette < ::Data.define(:key, :label, :fixed, :colors)
      # Returns the palette as a Hash with String keys, for JSON.
      def to_h = { "key" => key, "label" => label, "fixed" => fixed, "colors" => colors }
    end

    # One canvas a new sprite can start from: its +key+ and +label+, the
    # +width+ and +height+ in pixels, the pixel +ratio+ (<tt>[2, 1]</tt> for
    # C64 multicolor), the most +colors+ the whole canvas may use (+nil+: the
    # palette's), whether a pixel may be +transparent+, the hardware color
    # +slots+ in bit-pattern order (C64 multicolor sprites), the per-cell
    # rule +cell+ (+width+, +height+, +colors+, +global+: the colors every
    # cell shares) or +nil+, and the +export+ it writes.
    class GraphicsPreset < ::Data.define(:key, :label, :width, :height, :ratio, :colors, :transparent, :slots, :cell, :export)
      # Returns the preset as a Hash with String keys, for JSON.
      def to_h
        { "key" => key, "label" => label, "width" => width, "height" => height, "pixelRatio" => ratio,
          "colors" => colors && { "max" => colors, "transparent" => transparent, "slots" => slots },
          "cell" => cell && { "width" => cell[:size][0], "height" => cell[:size][1], "max" => cell[:colors], "global" => cell.fetch(:global, 0) },
          "export" => export }
      end
    end

    # One export of a graphics profile: its +key+ and the +params+ of the
    # encoder that writes it (bits per pixel, bit order, layout, padding,
    # index offset, wrappers, folder, ...), as the profile declares them.
    class GraphicsExport < ::Data.define(:key, :params)
      # Returns the encoder parameters as a Hash with camelCase String keys and
      # String values for symbols; a layout <tt>[:tiles, 8, 8]</tt> becomes
      # <tt>{ "kind" => "tiles", "width" => 8, "height" => 8 }</tt>, any other
      # layout <tt>{ "kind" => "rows" }</tt>.
      def to_h
        params.to_h do |name, value|
          [ name.to_s.camelize(:lower), GraphicsExport.json(name, value) ] #: [String, json_value]
        end
      end

      # Returns +value+ of the parameter +name+ for JSON (see #to_h).
      def self.json(name, value)
        return layout(value) if name.to_s == "layout"

        value.is_a?(Array) ? value.map { |item| item.is_a?(Symbol) ? item.to_s : item } : (value.is_a?(Symbol) ? value.to_s : value)
      end

      # Returns a layout as a Hash (see #to_h).
      def self.layout(value)
        kind, width, height = Array(value)
        width ? { "kind" => kind.to_s, "width" => width, "height" => height } : { "kind" => kind.to_s }
      end
    end

    # What WarpEngine Paint knows of a platform's graphics: the profile
    # +name+, its +palettes+ (the first is the default), the +presets+ a new
    # sprite starts from, the free size a sprite may have besides them
    # (+free_size+: <tt>[max_width, max_height]</tt>, or +nil+ for presets
    # only) and the +exports+ by key. Declared with
    # WarpEngine::Platform.graphics and a GraphicsBuilder block; a platform
    # turns Paint on by naming one (Builder#graphics).
    class Graphics < ::Data.define(:name, :palettes, :presets, :free_size, :exports)
      # Returns the size of the largest palette.
      def palette_size = palettes.map { |palette| palette.colors.size }.max.to_i

      # Returns the description for the developer tools, with the +meta+ data
      # the platform's exports add (+nil+ or e.g. <tt>"godot_tres"</tt>).
      def to_h(meta: nil)
        { "profile" => name, "meta" => meta, "palettes" => palettes.map(&:to_h), "presets" => presets.map(&:to_h),
          "freeSize" => free_size && { "maxWidth" => free_size[0], "maxHeight" => free_size[1] },
          "exports" => exports.transform_values(&:to_h) }
      end
    end

    # The graphics profile a platform names: the profile +name+ and the
    # +meta+ data its exports add (<tt>:aseprite_json</tt>,
    # <tt>:godot_tres</tt>, <tt>:love_lua</tt>), or +nil+.
    class GraphicsReference < ::Data.define(:name, :meta); end

    # The graphics DSL, the block of WarpEngine::Platform.graphics:
    #
    #   WarpEngine::Platform.graphics :c64 do
    #     palette :pepto, "Pepto", fixed: true, colors: %w[000000 ffffff 68372b ...]
    #     preset :sprite_hires, "Sprite (hires)", size: [ 24, 21 ], colors: 2, transparent: true, export: :sprite_hires
    #     export :sprite_hires, bpp: 1, order: :msb, layout: :rows, pad_to: 64, wrappers: %i[bin acme c], dir: "gfx"
    #   end
    class GraphicsBuilder
      # [name] the profile name
      def initialize(name)
        @name = name.to_s
        @palettes = []
        @presets = []
        @exports = {}
      end

      # Adds a palette: +key+, +label+, the +colors+ as <tt>rrggbb</tt>
      # strings (transparent entry left out) and whether it is +fixed+.
      def palette(key, label, colors:, fixed: false)
        @palettes << GraphicsPalette.new(key: key.to_s, label: label.to_s, fixed: fixed, colors: colors.map { |color| color.to_s.downcase }.freeze)
      end

      # Adds a preset (GraphicsPreset): +size+ is <tt>[width, height]</tt>,
      # +ratio+ the pixel ratio, +cell+ a Hash of +size+, +colors+ and
      # +global+.
      def preset(key, label, size:, export:, ratio: [ 1, 1 ], colors: nil, transparent: false, slots: [], cell: nil)
        @presets << GraphicsPreset.new(key: key.to_s, label: label.to_s, width: size[0], height: size[1], ratio: ratio,
                                       colors: colors, transparent: transparent, slots: slots.map(&:to_s).freeze,
                                       cell: cell, export: export.to_s)
      end

      # Lets a sprite have any size up to +max+ (<tt>[width, height]</tt>)
      # besides the presets.
      def free_size(max:) = @free_size = max

      # Adds the export +key+ with its encoder +params+ (see GraphicsExport).
      def export(key, **params) = @exports[key.to_s] = GraphicsExport.new(key: key.to_s, params: params.freeze)

      # Returns the Graphics.
      def build
        Graphics.new(name: @name, palettes: @palettes.freeze, presets: @presets.freeze, free_size: @free_size, exports: @exports.freeze)
      end
    end

    class << self
      # Declares the graphics profile +name+ with the GraphicsBuilder DSL;
      # a platform uses it by naming it (Builder#graphics). The builtin
      # profiles are in <tt>app/modules/platform/lib/graphics/</tt>; a host
      # may declare its own the same way. Returns the Graphics.
      def graphics(name, &block)
        builder = GraphicsBuilder.new(name)
        builder.instance_eval(&block)
        graphics_profiles[name.to_s] = builder.build
      end

      # Returns the declared graphics profiles, keyed by name.
      def graphics_profiles = (@graphics_profiles ||= {})
    end
  end
end
