module WarpEngine
  # The graphics profile of the modern engines (Phaser, Electron, Godot,
  # LÖVE, Ebitengine) for WarpEngine Paint: an editable starting palette
  # (DawnBringer 32), the usual sprite sizes and any size up to 2048×2048,
  # and a sprite sheet (an indexed PNG) with the animation data the engine
  # reads — named by the platform (Builder#graphics +meta+).
  Platform.graphics :modern do
    palette :db32, "DawnBringer 32", colors: %w[
      000000 222034 45283c 663931 8f563b df7126 d9a066 eec39a
      fbf236 99e550 6abe30 37946e 4b692f 524b24 323c39 3f3f74
      306082 5b6ee1 639bff 5fcde4 cbdbfc ffffff 9badb7 847e87
      696a6a 595652 76428a ac3232 d95763 d77bba 8f974a 8a6f30
    ]

    preset :s16, "16×16", size: [ 16, 16 ], export: :sheet
    preset :s32, "32×32", size: [ 32, 32 ], export: :sheet
    preset :s64, "64×64", size: [ 64, 64 ], export: :sheet
    free_size max: [ 2048, 2048 ]

    export :sheet, format: :png_sheet, dir: "assets"
  end
end
