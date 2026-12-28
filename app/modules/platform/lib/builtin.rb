module WarpEngine
  # The platforms the engine ships, each declared once with the Platform::Builder
  # DSL: its kinds (what a publish accepts, what the pipeline builds), where its
  # metadata comes from and which CI-neutral template builds it
  # (<tt>app/modules/ci/lib/platforms/<template>.yaml.erb</tt>), and the
  # runtimes its releases play in on the web (WarpEngine::Platform::Runtime).
  class Platform
    # The keys the web player of a Commodore machine plays its joystick with
    # (<tt>KeyboardEvent.code</tt> values): the arrows and Space, F9 switching
    # between the joystick and the machine's keyboard. The joystick is on at
    # the start for a software of the +categories+, the keyboard for the rest.
    COMMODORE_JOYSTICK = {
      "up" => "ArrowUp", "down" => "ArrowDown", "left" => "ArrowLeft", "right" => "ArrowRight",
      "fire" => "Space", "toggle" => "F9", "categories" => %w[game]
    }.freeze

    # The controls help of the Commodore machines beside the joystick rows
    # the EmulatorJS runtime generates.
    COMMODORE_CONTROLS = [
      { "keys" => %w[Gamepad], "action" => "Joystick" },
      { "keys" => [], "action" => "The other keys type on the machine's keyboard, by key position" } #: Runtime::Controls::row
    ].freeze

    # The controls help of DOS in EmulatorJS.
    DOS_CONTROLS = [
      { "keys" => [], "action" => "The keyboard goes straight to the program" } #: Runtime::Controls::row
    ].freeze

    # The controls help of the TIC-80 player: the keyboard plays the first
    # gamepad (by key position), gamepads play the four players.
    TIC80_CONTROLS = [
      { "keys" => %w[ArrowUp ArrowDown ArrowLeft ArrowRight], "action" => "D-pad" },
      { "keys" => %w[KeyZ], "action" => "A" },
      { "keys" => %w[KeyX], "action" => "B" },
      { "keys" => %w[KeyA], "action" => "X" },
      { "keys" => %w[KeyS], "action" => "Y" },
      { "keys" => %w[Gamepad], "action" => "Players 1 to 4" },
      { "keys" => %w[Escape], "action" => "Menu" }
    ].freeze

    define :tic80 do
      label "TIC-80"
      kind :package, ext: ".tic", required: true
      kind :source, ext: ".lua", always: true
      kind :html
      kind :docs, always: true
      kinds :win_x64, :linux_x64, :mac_x64
      metadata :lua
      libretro "tic80", name: "TIC-80"
      web :tic80, controls: TIC80_CONTROLS
      graphics :tic80
      version_source "sed -n 's/^-- version: //p' inc/meta/meta.header.lua 2>/dev/null | head -n 1 | tr -d '[:space:]'"
      file "inc/", why: "the Lua sources the pipeline joins into the cart"
    end

    define :ebitengine do
      label "Ebitengine"
      kind :html, required: true
      kinds :win_x86, :win_x64, :linux_x64, :linux_arm64
      kind :docs, optional: true
      kind :mac_x64, built: false
      kind :mac_arm64, built: false
      option :lint, label: "Lint", group: :check, values: %w[go-vet], description: "go-vet: the check step runs go vet ./..."
      graphics :modern, meta: :aseprite_json
      file "go.mod", why: "the Go module the pipeline builds with go build ."
      file "go.sum", need: :recommended, why: "the module checksums, for a reproducible build"
    end

    define :love do
      label "LÖVE"
      kind :html, required: true
      kinds :win_x64, :linux_x64, :mac_universal
      kind :docs, optional: true
      graphics :modern, meta: :love_lua
      file "main.lua", why: "the entry point LÖVE runs from the .love package"
      file "conf.lua", need: :optional, why: "the window and module settings LÖVE reads first"
    end

    # The later options (see the EmulatorJS runtime's +later_options+) that keep
    # the virtual drive of the +vice_xplus4+ core for a program that loads more
    # files as it runs. The core has that drive only while it autostarts the
    # disk; turning the true drive emulation on and off again in the running
    # core leaves it on. The autostart ends before frame 300: a switch during it
    # breaks the load, or is undone by its end.
    VIRTUAL_DRIVE = {
      "frame" => 400,
      "steps" => [ { "vice_drive_true_emulation" => "enabled" }, { "vice_drive_true_emulation" => "disabled" } ]
    }.freeze

    # The later options that start a disk of the +vice_x64sc+ core quickly: the
    # program itself loads through the virtual drive, turned on before the core
    # types its LOAD (between frames 60 and 150). At the end of the autostart
    # the core goes back to the true drive emulation by itself, so a program
    # with its own loader works; that drive's loads run in warp mode.
    QUICK_START = {
      "frame" => 100,
      "steps" => [ { "vice_drive_true_emulation" => "disabled" } ]
    }.freeze

    # The Commodore machines, built by one template: the label, the libretro
    # core and its name, the graphics profile, the toolchains, the core options
    # the web player starts the core with and the ones it sets later. The C16 is the Plus/4's
    # TED machine with 16 KB, so it runs on the same core, set to the C16.
    # That core finds no file on a .d64 with the true drive emulation on, so
    # both load their disks through the virtual drive, which VIRTUAL_DRIVE keeps.
    COMMODORE_MACHINES = {
      c64:   { label: "C64", core: "vice_x64sc", core_name: "VICE x64sc", graphics: :c64, builds: %w[acme oscar64 cc65],
               core_options: { "vice_autoloadwarp" => "disk_mute", "vice_warp_boost" => "enabled" }, later_options: QUICK_START }, #: commodore_machine
      plus4: { label: "Plus/4", core: "vice_xplus4", core_name: "VICE xplus4", graphics: :plus4, builds: %w[acme],
               core_options: { "vice_drive_true_emulation" => "disabled" }, later_options: VIRTUAL_DRIVE }, #: commodore_machine
      c16:   { label: "C16", core: "vice_xplus4", core_name: "VICE xplus4", graphics: :plus4, builds: %w[acme],
               core_options: { "vice_plus4_model" => "C16 PAL", "vice_drive_true_emulation" => "disabled" }, later_options: VIRTUAL_DRIVE } #: commodore_machine
    }.freeze

    COMMODORE_MACHINES.each do |machine, spec|
      define machine do
        label spec[:label]
        kind :package, ext: %w[.prg .d64], required: true
        kind :docs, optional: true
        kinds :win_x64, :linux_x64, :mac_arm64
        libretro spec[:core], name: spec[:core_name]
        graphics spec[:graphics]
        web :emulatorjs, core: :libretro, options: { "keyboardInput" => "enabled" }.merge(spec[:core_options]),
                        later_options: spec[:later_options], joystick: COMMODORE_JOYSTICK, controls: COMMODORE_CONTROLS
        ci template: "commodore", machine: machine.to_s
        file "main.asm", when: { build: [ nil, "acme" ] }, why: "the program ACME assembles"
        file "src/", when: { build: %w[oscar64 cc65] }, why: "the C sources the compiler builds"
        option :build, label: "Toolchain", group: :build, values: spec[:builds],
                       description: "acme (default): ACME on main.asm; oscar64: Oscar64 on src/**/*.c; cc65: cl65 on src/**/*.c and *.s (host/ folders left out)"
        if machine == :c64
          option :optimize, label: "Optimisation", group: :build, values: %w[0 1 2 3 size], description: "oscar64: the optimisation level (-O0…-O3, size: -Os); the compiler's default without it"
          option :outline, label: "Outliner", group: :build, values: %w[on], description: "oscar64: on adds -Oo (the outliner, smaller code)"
          option :net, label: "Network stack", group: :build, values: %w[ip65], description: "cc65: ip65 links the builder image's ip65 TCP/IP stack and its C64 drivers"
          option :sources, label: "More sources", group: :build, pattern: %r{\A[A-Za-z0-9_][A-Za-z0-9_/-]*\z}, list: 4,
                           description: "oscar64, cc65: more folders of C sources (relative paths, e.g. a library's), built like src/: in the build, on the include path and in the tests, their platform/c64/ and host/ folders split the same way"
        end
        option :programs, label: "More programs", group: :build, pattern: %r{\A[A-Za-z0-9_][A-Za-z0-9_/-]*\z}, list: 48,
                          description: "more files for the disk, one folder each (relative paths), built as <folder>.prg; with media: d64 they go onto the disk after the main program, under the folder's name. acme: the folder's main.asm, assembled from the repository's root; oscar64: the folder's C files with src/ (its main.c and app/ left out) and the sources folders"
        option :media, label: "Release medium", group: :build, values: %w[prg d64], description: "d64: the release is a disk image the pipeline writes with cc1541 around the program; prg (default): a program file"
        if machine == :c64
          option :format, label: "Code style", group: :check, values: %w[clang-format], description: "clang-format: the check step runs clang-format --dry-run -Werror over src/ and test/ (the repo's .clang-format)"
          option :test, label: "Tests", group: :check, values: %w[host all],
                        description: "host: the check step builds and runs every test/*_test.c with gcc; all: also every test/*_sim.c on the Oscar64 emulator"
          file ".clang-format", when: { format: %w[clang-format] }, why: "the code style clang-format checks src/ and test/ against"
          file "test/", when: { test: %w[host all] }, why: "the unit tests the check step runs"
        end
      end
    end

    define :godot do
      label "Godot"
      kind :html, required: true
      kinds :win_x86, :win_x64, :linux_x64, :mac_universal
      kind :docs, optional: true
      graphics :modern, meta: :godot_tres
      file "project.godot", why: "the Godot project the pipeline imports and exports"
      file "export_presets.cfg", why: "the export presets (Web and the desktop ones) the pipeline exports with"
    end

    define :phaser do
      label "Phaser"
      kind :html, required: true
      kind :docs, optional: true
      option :bundler, label: "Bundler", group: :build, values: %w[none vite], description: "none (default): src/*.js joined into game.js; vite: npm ci --ignore-scripts, then vite build"
      option :typecheck, label: "Type check", group: :check, values: %w[tsc], description: "tsc: the check step runs tsc --noEmit"
      option :lint, label: "Lint", group: :check, values: %w[eslint], description: "eslint: the check step runs eslint ."
      graphics :modern, meta: :aseprite_json
      file "src/", when: { bundler: [ nil, "none" ] }, why: "the src/*.js files joined into game.js"
      file "package.json", when: { bundler: %w[vite] }, why: "the npm project Vite builds"
      file "package-lock.json", when: { bundler: %w[vite] }, why: "the lock file npm ci installs from"
      file "vite.config.*", when: { bundler: %w[vite] }, why: "the Vite configuration, with a relative base"
    end

    define :electron do
      label "Electron"
      kind :linux_x64, required: true
      kind :win_x64, optional: true
      kind :docs, optional: true
      kind :mac_x64, built: false
      kind :mac_arm64, built: false
      version_source "sed -n 's/^[[:space:]]*\"version\"[[:space:]]*:[[:space:]]*\"\\([^\"]*\\)\".*/\\1/p' package.json 2>/dev/null | head -n 1",
                     file: "package.json"
      option :entry, label: "Entry", group: :build, values: %w[js tsc],
                     description: "js (default): the app ships as written; tsc: tsc -p tsconfig.build.json, then esbuild bundles src/preload/preload.ts and src/renderer/main.ts"
      option :typecheck, label: "Type check", group: :check, values: %w[tsc], description: "tsc: the check step runs tsc --noEmit"
      option :lint, label: "Lint", group: :check, values: %w[eslint], description: "eslint: the check step runs eslint ."
      graphics :modern, meta: :aseprite_json
      file "package.json", why: "the npm project: the app, its version and its build settings"
      file "package-lock.json", why: "the lock file npm ci installs from"
      file "tsconfig.build.json", when: { entry: %w[tsc] }, why: "the TypeScript build the pipeline runs"
    end

    define :golang do
      label "Go"
      variant :cli, default: true do
        kind :cli_linux_x64, required: true
        kind :cli_win_x64, optional: true
        kind :cli_linux_arm64, optional: true
        kind :cli_mac_x64, optional: true
        kind :cli_mac_arm64, optional: true
        kind :docs, optional: true
      end
      variant :gui do
        kind :linux_x64, required: true
        kind :win_x64, optional: true
        kind :linux_arm64, optional: true
        kind :html, optional: true
        kind :docs, optional: true
        kind :mac_x64, built: false
        kind :mac_arm64, built: false
      end
      option :lint, label: "Lint", group: :check, values: %w[go-vet], description: "go-vet: the check step runs go vet ./..."
      file "go.mod", why: "the Go module the pipeline builds with go build ."
      file "go.sum", need: :recommended, why: "the module checksums, for a reproducible build"
    end

    define :dos do
      label "DOS"
      kind :package, ext: ".zip", required: true
      kind :win_x86, optional: true
      kind :docs, optional: true
      libretro "dosbox_pure", name: "DOSBox Pure"
      graphics :dos
      web :emulatorjs, core: :libretro, launcher: "dos", isolated: true, controls: DOS_CONTROLS
      release_rule :tag
      directory_folder DosFolder
      option :programs, label: "Programs", group: :build, pattern: /\A[A-Z0-9_]{1,8}\z/, list: 4,
                        description: "the executables to build (upper-case 8.3 base names, at most 4); a name ending in W is the Win32 console build"
      option :format, label: "Code style", group: :check, values: %w[clang-format], description: "clang-format: the check step runs clang-format --dry-run -Werror over SOURCE/"
      option :test, label: "Tests", group: :check, values: %w[host], description: "host: the check step builds and runs the unit tests (SOURCE/test/unit) on the host"
      file "SOURCE/", why: "the C/C++ sources dos-build compiles with Open Watcom"
      file "SOURCE/.clang-format", when: { format: %w[clang-format] }, why: "the code style clang-format checks SOURCE/ against"
    end

    { batocera: "Batocera", retroarch: "RetroArch" }.each do |host, name|
      define host do
        label name
        kind :package, ext: ".tar.gz", required: true
        kind :docs, optional: true
        release_rule :tag
        ci template: "store_engine", host: host.to_s
        file "*.py", why: "the store engine: one Python file at the root"
      end
    end

    # The names of the platforms the engine ships.
    BUILTIN = builtin_definitions.keys.freeze
    # The builtin platform names; see Platform.names for the full list.
    NAMES = BUILTIN
  end
end
