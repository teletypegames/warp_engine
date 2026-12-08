module WarpEngine
  # The graphics profile of the C64 for WarpEngine Paint: the fixed Pepto and
  # Colodore palettes, hires and multicolor sprites, character sets and
  # bitmaps (multicolor at a 2:1 pixel ratio, cells with their color limits),
  # and a character background (a character set, a screen and a color map).
  # A sprite goes into a generated include file of its own (an ACME
  # <tt>!byte</tt> block, a binary or a C array) the game pulls in.
  #
  # Two packed forms are for games that draw cell by cell (any size in whole
  # cells; hires 8x8, multicolor 4x8 at 2:1): a packed picture is the count
  # of its distinct cells (0 for 256), their bitmaps in ascending order and
  # one run-length packed stream (a byte below $80: that many plus one
  # literal bytes follow; $80 or more: the next byte repeated b - $7D
  # times) of each cell's dictionary index, color pair and (multicolor)
  # color RAM value. A cell figure is its width and height in cells, then
  # per cell 0 (empty) or the cell: multicolor 1, the bitmap (%00
  # see-through), the color pair and the color RAM value; hires 1, the
  # bitmap and the color pair, or 2, a mask, the bitmap and the color pair
  # when the cell has see-through pixels. A cell's colors take their slots
  # by pixel count, the first one in the high nibble.
  #
  # A screen set is multicolor character screens, one a frame, sharing a
  # character set per band of character rows, for games that change the
  # background, $D022 and $D023 per row with a raster interrupt. The export
  # entry gives the bands ("rows:first code:most characters" each), the
  # colors of every row ("background,d022,d023" each) and optionally codes
  # (sorted or stable), fixed (pinned characters), colors (char or cell)
  # and map (rle or raw). The export writes an info block, per band the
  # characters by code and (colors: char) their color RAM values, the row
  # colors, and per frame the character codes (and with colors: cell a
  # color map), packed as the packed picture's tables unless raw.
  #
  # A bitmap set is multicolor bitmaps, one a frame, over a shared base
  # picture, for games that animate by copying only the cells that change;
  # every cell keeps one color RAM value through all frames. The export
  # entry gives the region ("column,row,width,height" in cells), the base
  # frame, the parts and optionally unions ("name:frames" each) and files
  # ("suffix:block,..." each). The export writes the base's bitmap, screen
  # and color RAM, per part and union the runs of its cells, and per frame
  # of a part its changed cells.
  Platform.graphics :c64 do
    palette :pepto, "Pepto", fixed: true, colors: %w[
      000000 ffffff 68372b 70a4b2 6f3d86 588d43 352879 b8c76f
      6f4f25 433900 9a6759 444444 6c6c6c 9ad284 6c5eb5 959595
    ]
    palette :colodore, "Colodore", fixed: true, colors: %w[
      000000 ffffff 813338 75cec8 8e3c97 56ac4d 2e2c9b edf171
      8e5029 553800 c46c71 4a4a4a 7b7b7b a9ff9f 706deb b2b2b2
    ]

    preset :sprite_hires,       "Sprite (hires)",       size: [ 24, 21 ], colors: 2, transparent: true, export: :sprite_hires
    preset :sprite_multicolor,  "Sprite (multicolor)",  size: [ 12, 21 ], ratio: [ 2, 1 ], colors: 4, transparent: true,
                                slots: %i[transparent shared_d025 own_d027 shared_d026], export: :sprite_multicolor
    preset :charset_hires,      "Charset (hires)",      size: [ 128, 128 ], cell: { size: [ 8, 8 ], colors: 2 }, export: :charset
    preset :charset_multicolor, "Charset (multicolor)", size: [ 64, 128 ], ratio: [ 2, 1 ], cell: { size: [ 4, 8 ], colors: 4, global: 3 }, export: :charset
    preset :bitmap_hires,       "Bitmap (hires)",       size: [ 320, 200 ], cell: { size: [ 8, 8 ], colors: 2 }, export: :bitmap_hires
    preset :background_chars,   "Background (characters)", size: [ 320, 200 ], cell: { size: [ 8, 8 ], colors: 2, global: 1 }, export: :charscreen
    preset :bitmap_multicolor,  "Bitmap (Koala)",       size: [ 160, 200 ], ratio: [ 2, 1 ], cell: { size: [ 4, 8 ], colors: 4, global: 1 }, export: :koala
    preset :packed_hires,       "Packed picture (hires)",      size: [ 320, 200 ], cell: { size: [ 8, 8 ], colors: 2 }, export: :packed_picture
    preset :packed_multicolor,  "Packed picture (multicolor)", size: [ 160, 200 ], ratio: [ 2, 1 ], cell: { size: [ 4, 8 ], colors: 4, global: 1 }, export: :packed_picture
    preset :figure_hires,       "Cell figure (hires)",         size: [ 64, 64 ], transparent: true, cell: { size: [ 8, 8 ], colors: 2 }, export: :cell_figure
    preset :figure_multicolor,  "Cell figure (multicolor)",    size: [ 32, 64 ], ratio: [ 2, 1 ], transparent: true, cell: { size: [ 4, 8 ], colors: 4, global: 1 }, export: :cell_figure
    preset :screens_multicolor, "Character screens (multicolor)", size: [ 160, 200 ], ratio: [ 2, 1 ], cell: { size: [ 4, 8 ], colors: 4, global: 3 }, export: :screen_set
    preset :bitmap_set_multicolor, "Bitmap set (multicolor)",     size: [ 160, 200 ], ratio: [ 2, 1 ], cell: { size: [ 4, 8 ], colors: 4, global: 1 }, export: :bitmap_set

    export :sprite_hires,      bpp: 1, order: :msb, layout: :rows, pad_to: 64, wrappers: %i[bin acme c], dir: "gfx"
    export :sprite_multicolor, bpp: 2, order: :msb, layout: :rows, pad_to: 64, wrappers: %i[bin acme c], dir: "gfx"
    export :charset,           bpp: 1, order: :msb, layout: [ :tiles, 8, 8 ], wrappers: %i[bin acme c], dir: "gfx"
    export :bitmap_hires,      encoder: :cell_attributes, layout: :c64_hires, wrappers: %i[bin acme], dir: "gfx"
    export :koala,             encoder: :cell_attributes, layout: :koala, load_address: 0x6000, wrappers: %i[bin], dir: "gfx"
    export :packed_picture,    encoder: :cell_dictionary, layout: :cells, wrappers: %i[acme c bin], dir: "gfx"
    export :cell_figure,       encoder: :cell_figure, layout: :cells, wrappers: %i[acme c bin], dir: "gfx"
    export :screen_set,        encoder: :screen_set, layout: :cells, wrappers: %i[acme c bin], dir: "gfx"
    export :bitmap_set,        encoder: :bitmap_set, layout: :cells, wrappers: %i[acme c bin], dir: "gfx"
    export :charscreen,        encoder: :tilemap, bpp: 1, order: :msb, layout: [ :tiles, 8, 8 ], wrappers: %i[acme c bin], dir: "gfx"
  end
end
