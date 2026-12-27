module WarpEngine
  # The graphics profile of the Plus/4 for WarpEngine Paint: the fixed TED
  # palettes (16 colors at 8 luminances, 128 entries; an entry's index is the
  # TED attribute, luminance in the high nibble, color in the low one), hires
  # and multicolor character sets, and hires and multicolor bitmaps (multicolor
  # at a 2:1 pixel ratio, cells with their color limits). The TED has no
  # hardware sprites. A bitmap's colors go out as the TED's two tables: the
  # screen (the cell's two color codes) and the attributes (their luminances).
  # A packed picture is the count of its distinct cells (0 for 256), their
  # bitmaps in ascending order and one run-length packed stream, as the C64's:
  # each cell's dictionary index, color codes and luminances.
  Platform.graphics :plus4 do
    palette :colodore, "Colodore (TED)", fixed: true, colors: %w[
      000000 171717 46070a 002a26 3e0246 003300 0f0d70 1f2100
      3e0e00 301700 0f2b00 460326 00310a 031761 1f0770 033100
      000000 262626 591417 013b37 510c59 054501 1e1c85 303200
      511c01 422700 1e3c00 590e37 014217 0f2675 301385 0f4300
      000000 373737 6d2327 0c4e49 641b6d 12580c 2e2c9b 414400
      642c0c 553800 2e4e00 6d1d49 0c5527 1d378a 41229b 1d5600
      000000 4a4a4a 813338 1a615d 792a82 206c1a 3f3db1 545700
      793d1a 684a07 3f6200 812d5d 1a6938 2d49a0 5433b1 2d6907
      000000 7b7b7b b86267 449690 af58b9 4ca144 706deb 878a1f
      af6e44 9d7c2b 70961f b85a90 449e67 5b7bd9 8762eb 5b9e2b
      000000 9b9b9b db8186 61b7b1 d176dc 69c360 8f8cff a8ab38
      d18d60 bf9c45 8fb738 db79b1 61c086 799bfd a880ff 79c045
      000000 e0e0e0 ffc3c9 a0fef8 ffb7ff a9ff9f d3d0ff edf171
      ffd19f ffe081 d3fe71 ffbaf8 a0ffc9 bbe0ff edc3ff bbff81
      000000 ffffff ffffff fdffff ffffff fffffd ffffff ffffc9
      fffffd ffffdb ffffc9 ffffff fdffff ffffff ffffff ffffdb
    ]
    palette :yape, "YAPE", fixed: true, colors: %w[
      000000 272727 600f10 00403f 560466 004b00 1a1a8c 353400
      531e00 472800 184300 610834 00471e 04297a 28138f 084800
      000000 373737 6f1e1f 004f4e 651375 045a05 2a2a9c 444400
      632e00 563800 285200 701743 00562e 14388a 38229e 175800
      000000 434343 7c2b2c 0b5c5b 722082 116711 3637a8 515000
      6f3a00 634400 345f00 7d2450 0a633a 214596 452fab 246500
      000000 555555 8d3c3d 1c6d6c 833193 227822 4748b9 626100
      804b11 745500 457000 8e3561 1b744b 3256a7 5640bc 357600
      000000 797979 b26162 409190 a755b7 469d47 6c6cde 868614
      a57035 997a22 6a9415 b35986 3f9870 567bcc 7a64e1 599a22
      000000 a9a9a9 e19091 70c1c0 d785e7 76cc76 9c9cff b6b644
      d5a065 c8a952 9ac445 e289b5 6fc8a0 86aafb aa94ff 89ca52
      000000 c7c7c7 ffafb0 8fe0df f6a3ff 94eb95 babaff d4d462
      f3be83 e7c870 b8e263 ffa7d4 8de7be a4c9ff c8b3ff a8e870
      000000 fafafa ffe2e3 c2ffff ffd6ff c7ffc8 ededff ffff95
      fff1b6 fffba3 ebff96 ffdaff c0fff1 d7fcff fbe6ff dbffa3
    ]

    preset :charset_hires,      "Charset (hires)",      size: [ 128, 128 ], cell: { size: [ 8, 8 ], colors: 2 }, export: :charset
    preset :charset_multicolor, "Charset (multicolor)", size: [ 64, 128 ], ratio: [ 2, 1 ], cell: { size: [ 4, 8 ], colors: 4, global: 3 }, export: :charset
    preset :bitmap_hires,       "Bitmap (hires)",       size: [ 320, 200 ], cell: { size: [ 8, 8 ], colors: 2 }, export: :bitmap_hires
    preset :bitmap_multicolor,  "Bitmap (multicolor)",  size: [ 160, 200 ], ratio: [ 2, 1 ], cell: { size: [ 4, 8 ], colors: 4, global: 2 }, export: :bitmap_multicolor
    preset :packed_hires,       "Packed picture (hires)",      size: [ 320, 200 ], cell: { size: [ 8, 8 ], colors: 2 }, export: :packed_picture
    preset :packed_multicolor,  "Packed picture (multicolor)", size: [ 160, 200 ], ratio: [ 2, 1 ], cell: { size: [ 4, 8 ], colors: 4, global: 2 }, export: :packed_picture

    export :charset,           bpp: 1, order: :msb, layout: [ :tiles, 8, 8 ], wrappers: %i[bin acme c], dir: "gfx"
    export :bitmap_hires,      encoder: :ted_attributes, layout: :ted_hires, wrappers: %i[acme c bin], dir: "gfx"
    export :bitmap_multicolor, encoder: :ted_attributes, layout: :ted_multicolor, wrappers: %i[acme c bin], dir: "gfx"
    export :packed_picture,    encoder: :ted_dictionary, layout: :cells, wrappers: %i[acme c bin], dir: "gfx"
  end
end
