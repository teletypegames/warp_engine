module WarpEngine
  # The graphics profile of TIC-80 for WarpEngine Paint: the editable
  # Sweetie 16 palette (part of the cart), 8×8 tiles, 16 and 32 pixel
  # sprites built of tiles, a 256-tile bank, the 240×136 screen and a
  # 240×136 background exported as tiles and a map (the cart's MAP). A sprite
  # goes into the cart's <tt>-- <TILES></tt> sections (4 bits per pixel,
  # 8×8 tiles, the low nibble the left pixel), at the tile its file names.
  Platform.graphics :tic80 do
    palette :sweetie16, "Sweetie 16", colors: %w[
      1a1c2c 5d275d b13e53 ef7d57 ffcd75 a7f070 38b764 257179
      29366f 3b5dc9 41a6f6 73eff7 f4f4f4 94b0c2 566c86 333c57
    ]

    preset :tile,     "Tile 8×8",     size: [ 8, 8 ],     colors: 16, transparent: true, export: :cart
    preset :sprite16, "Sprite 16×16", size: [ 16, 16 ],   colors: 16, transparent: true, export: :cart
    preset :sprite32, "Sprite 32×32", size: [ 32, 32 ],   colors: 16, transparent: true, export: :cart
    preset :bank,     "Bank 128×128", size: [ 128, 128 ], colors: 16, transparent: true, export: :cart
    preset :screen,   "Screen",       size: [ 240, 136 ], colors: 16, export: :png
    preset :background, "Background (map) 240×136", size: [ 240, 136 ], colors: 16, transparent: true, export: :map

    export :cart, bpp: 4, order: :lsb, layout: [ :tiles, 8, 8 ], index_offset: 1, transparent_as: 0, wrappers: %i[tic80_lua tic80_chunk]
    export :png, format: :png_indexed, dir: "assets"
    export :map, encoder: :tilemap, bpp: 4, order: :lsb, layout: [ :tiles, 8, 8 ], index_offset: 1, transparent_as: 0, wrappers: %i[tic80_lua]
  end
end
