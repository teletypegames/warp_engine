module WarpEngine
  # The graphics profile of the C64 for WarpEngine Paint: the fixed Pepto and
  # Colodore palettes, hires and multicolor sprites, character sets and
  # bitmaps (multicolor at a 2:1 pixel ratio, cells with their color limits),
  # and a character background (a character set, a screen and a color map).
  # A sprite goes into a generated include file of its own (an ACME
  # <tt>!byte</tt> block, a binary or a C array) the game pulls in.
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

    export :sprite_hires,      bpp: 1, order: :msb, layout: :rows, pad_to: 64, wrappers: %i[bin acme c], dir: "gfx"
    export :sprite_multicolor, bpp: 2, order: :msb, layout: :rows, pad_to: 64, wrappers: %i[bin acme c], dir: "gfx"
    export :charset,           bpp: 1, order: :msb, layout: [ :tiles, 8, 8 ], wrappers: %i[bin acme c], dir: "gfx"
    export :bitmap_hires,      encoder: :cell_attributes, layout: :c64_hires, wrappers: %i[bin acme], dir: "gfx"
    export :koala,             encoder: :cell_attributes, layout: :koala, load_address: 0x6000, wrappers: %i[bin], dir: "gfx"
    export :charscreen,        encoder: :tilemap, bpp: 1, order: :msb, layout: [ :tiles, 8, 8 ], wrappers: %i[acme c bin], dir: "gfx"
  end
end
