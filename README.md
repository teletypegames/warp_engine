# WarpEngine

A mountable Rails engine that turns any Rails application into a retro
software catalog: catalog models, a CI-pipeline-callable release updater, a
public read-only JSON API, and optional ActiveAdmin resources that plug into
your app's existing admin.

Repository: `https://git.teletypegames.org/engines/warp_engine`

## Features

- **Catalog domain**: `Software`, `Release`, `ReleaseAsset`, `SoftwareLink`,
  `SoftwareSource`, `SoftwareFork`, `PlatformLink`, `SoftwareImage`, `Download` models with soft-delete
  semantics and download statistics.
- **Access control**: roles declared in the initializer for the admin and the Admin API,
  down to "only their own software" (see *Access control*).
- **Platform registry**: `WarpEngine::Platform` is the one place a platform is
  named, and each platform is declared once (`app/modules/platform/lib/builtin.rb`):
  the asset kinds it accepts and requires, which of them its pipeline builds, where
  its metadata comes from and its CI template. `Platform.names` lists them,
  `Platform.find!("godot")` answers with a value object that knows its `label`,
  `expected_kinds`, `built_kinds` and publishes an upload (`#publish`). Reference it
  instead of writing a platform list of your own — `PlatformLink::SUPPORTED_PLATFORMS`
  is kept as an alias of `Platform::NAMES`.
- **Runtimes (3.1)**: a release can play on the web in a runtime the engine keeps
  once, instead of a self-contained `html` build per release — EmulatorJS for the
  C64 and the Plus/4, the TIC-80 player, a host's own. A platform binds to one or
  more runtimes, a runtime serves many platforms, the page is rendered at
  `/play/<name>/<version>`. See *Runtimes*.
- **Asset checklist**: `rake warp_engine:builds:check` prints, per software and
  release, which release assets exist and which the platform's pipeline could
  still deliver. See *Which assets are missing*.
- **CI-callable updater**: your build pipeline uploads artifacts over HTTP
  and calls one endpoint — WarpEngine extracts archives, parses metadata
  and upserts the catalog records. Supported platforms out of the
  box: TIC-80, Ebitengine, LÖVE, C64, Plus/4, C16, Godot, Phaser. Authenticated by
  a shared secret or by per-owner database tokens with expiry and scopes
  (`ApplicationToken`, managed in the admin).
- **Pluggable access**: a host supplies a policy and the catalog gains prices,
  entitlements and gated downloads — and *says so* in its API, so clients can
  show a paid title as paid instead of failing at the download. Default `:open`
  is the catalog as it always was.
- **Client sign-in**: an RFC 8628 device authorization grant for clients with no
  browser of their own, over the host's own user model. Off unless configured.
- **Host-owned image library**: the catalog links a software to its images and
  publishes their URLs, but the image model, its files, its endpoint and its
  admin page belong to the host — the same model can serve avatars or anything
  else the site has (see *Images*).
- **Pluggable storage**: artifacts are served through a storage adapter
  (`:local` by default); a host can serve them from an object store without
  patching the engine.
- **Feeds (1.11, one shape since 2.0)**: the formats the catalog leaves the engine
  in, side by side — the JSON API, directories and an Assembly64 server — each built the
  same way, the last two over one shared decision of what is in the selection
  (`WarpEngine::Catalog::Selection`), with room for types of the host's own. See *Feeds*.
- **llms.txt (optional, 18.1)**: `/llms.txt` and `/llms-full.txt` for AI agents — the
  catalog API, the feeds and the Admin API in one Markdown index, and every public title in
  the full one (`feed :llms, type: :llms_txt`). See *For AI agents*.
- **Directories (optional, 1.2)**: a platform's latest public builds as a flat,
  versionless folder with a plain-text `INDEX.TXT`, kept up to date by the engine
  itself — for clients too small to speak JSON over HTTPS (a C64 reading it over
  FTP). Off unless configured.
- **Assembly64 (optional, 1.11)**: the catalog as an Assembly64 search server, so a
  C64 Ultimate finds and runs its titles from the menu. Off unless configured.
- **Sync (optional, 4.5; 5.0)**: releases copied between engines — outbound to the
  peers this engine pushes to, inbound from the peers it accepts — each direction with
  its own filters (software, category, platform, status, channel, asset kind), a
  per-software switch, protection of what the CI published here, an event log linked to
  each software, and transports behind one interface (`http`: another engine's `/build`
  endpoints, a host may add its own). Off unless configured. See *Sync*.
- **Publish events**: every published release emits
  `ActiveSupport::Notifications` (`warp_engine.publish`), so hosts can react
  to new builds without model callbacks.
- **Public JSON API**: catalog listing, highlighted title, per-platform build
  matrix, download tracking, and a static file server for web-playable builds.
- **Admin (optional)**: if the host runs ActiveAdmin, WarpEngine contributes
  ready-made resources — a catalog editor with nested release/asset forms, a
  file manager with a picker mode, and download statistics. Without ActiveAdmin the engine runs headless
  (API + updater only). In English and Hungarian.
- **More than one language**: the names of statuses, categories and tags in every language of
  the catalog. See *Languages*.
- **Admin API (optional, 1.0)**: everything the admin does, as a JSON API under
  `/api/admin/v2`, turned on in the initializer, described by a live OpenAPI 3.1
  document and served to LLM agents as an MCP server. Off unless configured.
- **Pluggable CI**: pipeline configs, repo sync, build triggers and secret
  provisioning all go through one adapter. Woodpecker ships with the engine
  (`WarpEngine::Ci::Woodpecker`) and is the default; `:none` turns CI off, and
  another server is a host-supplied object.

## Requirements

- Rails >= 8.1
- A relational database (developed and tested against MySQL 8)
- Optional: ActiveAdmin + Devise in the host app for the admin UI

## Example stack (docker compose)

A whole studio on one machine — the catalog app, a Gitea SCM and Woodpecker CI,
wired together by one `bin/setup` — lives in its own repository:
[engines/warp-engine-example](https://git.teletypegames.org/engines/warp-engine-example)
(until 5.1.0 it was `examples/compose` here). It takes this gem from the registry,
and `compose.engine.yml` there runs it against a checkout of this repository.
The sections below use that stack's addresses (`http://localhost:8080`,
`docker compose exec app …`).

### Stores for your catalog

The engine serves the Batocera and RetroArch store engines for *this* catalog
(see *Store engines*): once the catalog has a `we-batocera` (or `we-retroarch`)
release, a box installs with one line:

```sh
curl -fsSL http://192.168.1.20:8080/api/stores/batocera/install.sh | sh
```

The box has to reach the catalog at the address it sees (your machine's LAN
address for the example). The store's name, id, listing rule and logo are the
defaults worked out from the catalog until you set them on the *Store Engines*
admin page or through the Admin API (`client_configs`).

The C64, Plus/4 and DOS clients read files, not the API: the example writes the
`c64`, `plus4` and `dos` directories (see *Directories*) and serves them with two small
containers, `directory-http` (plain HTTP, the way a C64 with a network cartridge can
fetch them) and `directory-ftp` (anonymous, read-only, passive FTP for WEDOS). For a
real machine on your network set `DIRECTORY_HTTP_URL`, `DIRECTORY_FTP_URL` and
`DIRECTORY_FTP_ADDRESS` in `.env` to your machine's address; the clients themselves are
pointed there with their own config file (`WE64.CFG`, `WEDOS.CFG`).

### Publish a release by hand

The updater contract is nothing but a handful of HTTP calls, so you can play
the role of the CI pipeline yourself. The seed stores `UPDATE_SECRET` as an
application token for this:

```sh
# 1. Fake a build: metadata, a web build and a windows artifact, named by
#    convention (the love platform requires the .html.zip web build)
cat > demo-0.1.0.metadata.json <<'JSON'
{ "name": "demo", "title": "Demo Game", "author": "You", "desc": "Hello", "license": "MIT", "category": "demo" }
JSON
echo '<h1>demo</h1>' > index.html && zip demo-0.1.0.html.zip index.html
echo hello > game.bin && zip demo-0.1.0-win-x64.zip game.bin

# 2. Upload them (one request per file)
for f in demo-0.1.0*; do
  curl -fs -H "X-Update-Secret: example-update-secret" \
    -F "file=@$f" "http://localhost:8080/build/upload?name=demo&version=0.1.0"
done

# 3. Publish the release
curl -X POST -H "X-Update-Secret: example-update-secret" \
  "http://localhost:8080/build/publish?platform=love&name=demo&version=0.1.0"
```

`GET /api/software` now lists *Demo Game* with `html` and `win_x64` assets,
`http://localhost:8080/file/demo/0.1.0/html/index.html` serves the extracted web
build, and `GET /api/download?path=demo/0.1.0/demo-0.1.0-win-x64.zip` serves the
artifact while logging a download record.

## Installation

From the git repository:

```ruby
# Gemfile
gem "warp_engine", git: "https://git.teletypegames.org/engines/warp_engine.git"
```

Or from the Forgejo rubygems registry, which is where **tagged releases** land — a
version rather than whatever a branch happens to hold:

```ruby
source "https://git.teletypegames.org/api/packages/engines/rubygems" do
  gem "warp_engine", "~> 0.5"
end
```

The registry is publicly readable, so no credential is needed to install from it. Use a
**block-scoped** source rather than a second global one: with two global sources Bundler
cannot say which gem came from where.

Then:

```sh
bundle install
rails g warp_engine:install   # initializer, image library (model + endpoint), migrations
rails db:migrate
```

```ruby
# config/routes.rb
namespace :api do
  # The image library is yours; the engine only publishes these URLs.
  get "image/:id", to: "images#show"
end

# keep the mount the last entry so your own routes win
mount WarpEngine::Engine => "/"
```

## Configuration

The initializer is a block without a parameter; each line names one setting.
Everything below is optional.

```ruby
# config/initializers/warp_engine.rb
Rails.application.config.to_prepare do
  WarpEngine.configure do
    # Where CI drops build artifacts
    file_container_path ENV.fetch("FILE_CONTAINER_PATH", "/softwares")

    # Where the site this catalog belongs to lives. The admin links a software
    # to its public page from here; left nil, the link is left out.
    site_url ENV["SITE_URL"]

    # Your image model (see "Images" below). "Image" is the default.
    # image_class "Media::Picture"
    # image_adapter MyImageLibrary.new

    # Shared secret for the /build/* endpoints.
    # nil => the endpoints reject every request.
    update_secret ENV["UPDATE_SECRET"]

    # Authentication source for /build/* — an exclusive choice:
    #   :env      — the shared secret above is accepted (default)
    #   :database — only WarpEngine::Access::ApplicationToken records with the
    #               "update" scope are accepted; the shared secret stops
    #               working the moment you switch.
    # :database mode also requires the owner class every token belongs to:
    # application_tokens from: :database, owner: "AdminUser"

    # Size cap for /build/upload and the admin file manager, in bytes (default 500MB).
    # max_upload_size 500 * 1024 * 1024

    # Owner isolation: a database token may only upload/publish softwares
    # owned by its own owner (unrestricted tokens are exempt). Enable only
    # after backfilling owners — ownerless softwares are claimable by anyone.
    # enforce_software_ownership true

    # User agents whose downloads the statistics leave out ("*" matches anything).
    # ignore_user_agents "warpstore/*"

    # Which CI server builds the games (see "CI" below). Without this line it is
    # Woodpecker, configured from WOODPECKER_URL / WOODPECKER_API_TOKEN; naming
    # it is better, because then the settings are here in the open.
    # ci :woodpecker do
    #   url       ENV["WOODPECKER_URL"]
    #   api_token ENV["WOODPECKER_API_TOKEN"]
    #   platform :godot, builder: "registry.example/godot-builder:4.6"
    #   platform :dos,   builder: "registry.example/dos-builder:latest", scm_release: true
    # end
    # ci :none   # this host builds nothing

    # Who may see a title and who may download it (see "Access" below).
    # :open (default) lists everything and serves everything.
    # access_policy MyStore::AccessPolicy.new

    # Client sign-in (see "Client sign-in" below). nil (default) means there is
    # none: /api/auth/* answers 404 and GET /api/service reports auth: null.
    # access_token_owner_class  "User"
    # identity_verification_url "/devices"
    #
    # How to recognise a caller with a session instead of a bearer token.
    # subject_resolver { |request| request.env["warden"]&.user }

    # How big a catalog page is when a client asks for one without saying, and the
    # most it may ask for (see "Paging and filters").
    # catalog_page_size     48
    # catalog_max_page_size 200

    # Which stores a graphical client offers on its first run (see "Store registry").
    # By default this catalog alone, named by the host name of its address.
    # store_name "My Studio"
    # store_registry [ :own, { name: "Friends' Games", catalog_url: "https://friends.example" } ]

    # Flat, versionless copies of a platform's latest builds (see "Directories"),
    # and the other feeds (see "Feeds"). None by default.
    # directory :c64, kind: "package", path: "directories/C64", extension: ".PRG", name_length: 16
    # feed :assembly64, type: :assembly64, platforms: %w[c64], hosts: %w[a64.example.org]
  end
end
```

An unknown setting stops the boot with a `NoMethodError`, an unknown CI or platform
key with an `ArgumentError`, a feed (a directory among them) that does not check out with
a `WarpEngine::ConfigurationError`. `to_prepare` runs the block again on every code
reload; a feed (by key), an additional resource (by subject and association) and a
platform (by name) replace their earlier selves instead of adding up.

The block may also take the configuration as a parameter and set its attributes
— `WarpEngine.configure { |c| c.site_url = ENV["SITE_URL"] }`, the form before 1.8.
Both write the same `WarpEngine.config`, and the attribute names are the ones the
sections below mention.

## Types (RBS)

The whole engine is typed: every module, class, constant and method of `app/` and `lib/`
has an RBS signature in `sig/`, shipped with the gem (`sig/warp_engine/` mirrors the source
file by file; `sig/rbs_rails/` holds the models' columns, associations and scopes;
`sig/manifest.yaml` names the standard libraries they use). Steep checks the engine at the
strict level, and `sig/` resolves on its own with the Rails signatures of
[gem_rbs_collection](https://github.com/ruby/gem_rbs_collection), the way a host loads it.

The seams a host fills with an object of its own are interfaces and base classes there:

| Seam | Interface | Set with |
|---|---|---|
| Storage | `WarpEngine::Storage::_Adapter` | `storage` |
| Access policy | `WarpEngine::Access::Policy::_Policy` | `access_policy` |
| Images | `WarpEngine::Catalog::Images::_Adapter` (+ the optional `_FilePaths`) | `image_adapter` |
| CI | `WarpEngine::Ci::_Adapter` | `ci` |
| Scm | `WarpEngine::Ci::Scm::_Adapter` | `scm` |
| Store registry | `WarpEngine::Clients::StoreRegistry::_Registry` | `store_registry` |
| Sync transport | subclass of `WarpEngine::Feeds::Sync::Transport` | `register_sync_transport` |
| Feed type | subclass of `WarpEngine::Feeds::Base` (`Static`, `Dynamic`, `Pushing`, `Receiving`) | `register_feed_type` |
| Delivery log | subclass of `WarpEngine::Feeds::DeliveryLog` | a pushing type's `delivery_log` |
| Session subject | `WarpEngine::_SubjectResolver` | `subject_resolver` |
| Admin API authentication | `WarpEngine::Admin::Api::_Authenticator` | `admin_api { authenticator … }` |
| Local component | subclass of `WarpEngine::Local::Provider` | `WarpEngine::Local::Providers.register` |

A host that type-checks its own adapter declares it against the interface and lets
Steep compare the two; [`rbs collection`](https://github.com/ruby/rbs/blob/master/docs/collection.md)
picks up the gem's `sig/` from the `Gemfile.lock`:

```rbs
# sig/my_storage.rbs in the host
class MyStorage
  include WarpEngine::Storage::_Adapter
end
```

In the engine, `bundle exec rake types` checks it all: `sig/` alone (as a host loads it),
then Steep over `app/` and `lib/` (the `Steepfile`; `steep/stubs` declares the few
libraries without collection signatures, such as ActiveAdmin and apipie, and is not
shipped). CI runs it in the `steep` step. A method that changes its parameters or its
return changes its signature in the same commit. After a migration,
`RAILS_ENV=test bundle exec rake types:models` regenerates `sig/rbs_rails` from the test
database ([rbs_rails](https://github.com/pocke/rbs_rails), a development dependency).

## Host records on a catalog page

The engine owns the catalog; everything else a site wants to keep next to a
software — SEO metadata, notes, legal text, translations — belongs to the host.
`additional_resources` lets the host put its own fields on the engine's admin
page for a software without the engine knowing what they are:

```ruby
# The association is the host's; the engine's models all run a load hook.
ActiveSupport.on_load(:warp_engine_software) do
  has_many :seo_metadata, as: :subject, class_name: "Seo::Metadata", dependent: :destroy

  accepts_nested_attributes_for :seo_metadata, allow_destroy: true
end

WarpEngine.configure do
  # the association above, on the engine resource it hangs on, under a fieldset title;
  # multiple: false for a has_one
  additional_resource :seo_metadata, on: :software, label: "SEO", multiple: true do
    permit :id, :locale, :title, :description, :og_type, :_destroy

    form do |f|
      f.input :locale
      f.input :title
    end
  end
end
```

The engine adds the `permit`ted attributes to the software form's strong parameters
and renders `form` in a fieldset of its own. It never loads the host's class, so
none (the default) leaves the admin page exactly as it was.

Give it an `api_schema` and it also appears in the Admin API, at
`/api/admin/v2/softwares/{id}/extras/{association}`:

```ruby
api_schema do
  integer :id
  string  :locale, enum: %w[en hu]
  string  :title, :description, :og_type, null: true   # ["string", "null"]
end
```

The schema describes one entry: an object whose properties carry the attribute
names in camelCase (`ogType`), as the API writes them. `string`, `integer`,
`number`, `boolean`, `array` and `object` take any number of names; `null: true`
lets a property be null (its `enum` gets a `nil`), and every other option goes
into the property as it is (`format: "date-time"`). A ready OpenAPI Schema Object
works too: `api_schema({ type: "object", ... })`. Without an `api_serializer`
(a block that gets the record) the permitted attributes are written in camelCase.

`config.additional_resources` holds the `WarpEngine::Feeds::AdditionalResource`s these
lines build; the class takes the same settings as keywords (`subject:`,
`association:`, `label:`, `multiple:`, `permitted:`, `fields:`, `api_schema:`,
`api_serializer:`).

## The updater contract

Publishing a release from CI is two steps:

1. **Upload** build artifacts into the release's folder of `file_container_path`
   (`<name>/<version>/`, see [File layout](#file-layout)), named by convention:
   `<name>-<version>.metadata.json`, `<name>-<version>.html.zip`,
   `<name>-<version>-win-x64.zip`, `<name>-<version>.tic`, ... (each platform
   declares which asset kinds it expects — see `GET /api/builds`). Push them
   over HTTP — one request per file, `upload` scope, optional `sha256`
   integrity check:

   ```sh
   curl -H "X-Update-Secret: $UPDATE_SECRET" \
     -F "file=@mygame-1.2.0.html.zip" \
     "https://your-host/build/upload?name=mygame&version=1.2.0"
   ```

2. **Publish the release**:

   ```sh
   curl -X POST -H "X-Update-Secret: $UPDATE_SECRET" \
     "https://your-host/build/publish?platform=tic80&name=mygame&version=1.2.0"
   ```

The metadata file (`<name>-<version>.metadata.json`, or the `-- key: value` header of
a TIC-80 cartridge's source) is what fills the `Software` record: `name`, `title`,
`author`, `desc`, `license`, and optionally `site` and `repo`, which become external
links, and `category` — a value of the catalog's `category` tag (see *Named tags*), which a
client may group titles by. Every key is optional but `name`; an absent `category` is `null` in the API
and a client draws no category axis until a catalog publishes one. A category the catalog
does not have is left out with a warning (`/build/check` reports it), and so is the whole key
on a catalog without the `category` tag. `directory_name` names the
title's file on a directory (see *Directories*); a publish without it keeps the one set in the admin.
`notes` (plain text, at most 2000 characters, longer is cut) are the release notes of that version: they are kept
on the release, not the software, are its `notes` in the catalog, and go into the release's ActivityPub post.
The generated pipelines fill them in: when the repository has a `RELEASE_NOTES.md` and the metadata has no
`notes`, the upload step takes the section whose heading is the version (`## 1.2.0`, `## v1.2.0 - 2026-12-10`) when
the file is a changelog of versions, and the whole file otherwise (`scripts/notes.sh`, needs `jq`).

**Status and category are named tags the engine declares** (see *Named tags*): `status`
(required, default `development`; `released`, `demo`, `development`, `archived`) and
`category` (optional; `game`, `tool`, `app`). A host replaces either with a `tag` of the
same key, or takes it away with `remove_tag` — nothing in the engine or its clients counts
on them. `Software#status` and `Software#category` read and write them; a publish never
sets the status (the admin decides it). Which softwares the public feeds and the store
engines get is not a property of a status but an *audience rule* (see *Audiences*).

**Each kind is required, expected or optional on its platform.** A *required* kind
must be uploaded, or the publish answers `422` with the missing kinds and records
nothing: the `package` on tic80, c64, plus4, c16 and dos, the `html` build elsewhere.
Every other kind the platform registers is *expected*: a publish without it goes
through, and the checklist below reports it missing. An *optional* kind may be absent
for good (DOS's `win_x86`, the Win32 build only some programs have) and is not
counted as missing. `GET /api/builds` lists all three per platform.

**A version older than the newest one published is refused** with `409`: it would
become the latest release and bring back its metadata. Publishing the same version
again, a newer one, or any `dev-` version goes through; a version `Gem::Version`
cannot read is not compared.

WarpEngine extracts the archives, parses the metadata (JSON, or the Lua
comment header for TIC-80), and upserts the `Software`, `SoftwareLink`, `SoftwareSource`,
`Release` and `ReleaseAsset` records in a single transaction. Previously
deleted records are resurrected on re-ingest.

### Updater authentication

The `X-Update-Secret` header carries one of two credentials, selected by
`application_token_source` — the modes are exclusive, the endpoint never
accepts both:

- **`:env`** (default): the single shared secret from `update_secret`.
- **`:database`**: `WarpEngine::Access::ApplicationToken` records. Each token
  belongs to an owner (the class named by `application_token_owner_class`,
  e.g. `AdminUser`), carries a free-form scope list — publishing requires
  the `"update"` scope, `/build/upload` the `"upload"` scope — and an
  optional expiry. Tokens are created in the admin
  (*App Tokens*): the plain token is generated server-side and shown exactly
  once after creation; only its SHA256 digest is stored. Deleting a token in
  the admin revokes it (soft delete), and `last_used_at` records when each
  token last authenticated successfully.

When switching to `:database`, create the tokens and move your pipelines to
them first — the flip invalidates the shared secret immediately.

## Which assets are missing (rake)

A release is complete when it carries every asset kind its platform can
produce. Nothing enforces that — a pipeline step can fail, a platform can gain
a target, a title can be published from a laptop — so the engine ships a
checklist:

```
$ bin/rails warp_engine:builds:check

WarpEngine release asset coverage — latest release per software
expected: the kinds a platform's updater registers · [ ] the CI builds it · [-] the CI does not, upload it by hand · [~] optional, may be absent

rabbitroller  ebitengine  v1.1.1  3/7
  [x] html
  [x] win_x64
  [x] linux_x64
  [ ] win_x86
  [ ] linux_arm64
  [-] mac_x64
  [-] mac_arm64

The CI can build these and the release does not have them:
  rabbitroller v1.1.1 (ebitengine): win_x86, linux_arm64

12 softwares, 12 releases, 61/78 assets present, 11 missing from CI-built kinds
4 softwares are missing an asset the CI builds
2 assets are expected but this CI does not build them
```

Three markers, three different facts:

| Marker | Meaning |
| --- | --- |
| `[x]` | the release has this asset |
| `[ ]` | the platform expects it **and** the CI pipeline builds it — a real gap |
| `[-]` | the platform expects it but this CI cannot build it (ebitengine's macOS targets need osxcross) — a manual upload, or nothing |
| `[+]` | the release has an asset the platform does not expect |

The expectations come from two places, and the difference is the point:
`WarpEngine::Platform#expected_kinds` is what the **updater** can ingest, and
the CI adapter's `built_kinds(platform)` is what the **pipeline** produces. An
adapter that cannot answer (no CI configured, or a platform with no builder)
returns nil, and then nothing is excused: every missing kind is reported as a
gap.

Options are environment variables, so the task composes in a shell:

| Variable | Effect |
| --- | --- |
| `NAME=rabbitroller` | one software |
| `PLATFORM=ebitengine` | one platform |
| `RELEASES=all` | every release, not just the newest one per software |
| `ONLY=missing` | only the releases that are short of a CI-built asset |
| `STRICT=1` | exit non-zero when anything is missing (for CI) |

The newest release is the newest non-`dev-` version, the same rule the catalog
API uses when it names a title's latest release.

The same numbers are available as objects: `WarpEngine::Publish::AssetCoverageService.new(...)`
answers `#rows`, `#missing_rows` and `#totals`, and
`WarpEngine::Publish::AssetCoverageReport` is what renders them.

## Platform integrity (rake)

Every platform is named in many places — its definition, its CI template, the web
runtimes it plays in, the store engines, the directories, the host's CI and tooling
settings and the catalog's records — and a new platform or a change to one easily
leaves one of them behind. This task checks that they agree:

```bash
bin/rails warp_engine:platforms:check                     # every platform
bin/rails warp_engine:platforms:check PLATFORMS=c64,tic80 # some of them
bin/rails warp_engine:platforms:check DATA=0 FORMAT=json  # without the database, as JSON
```

It exits 1 when it finds an error, so a CI can run it. What it checks, per platform
and per variant:

| Area | Errors | Warnings |
| --- | --- | --- |
| Definition | a name the CI cannot serve, no required kind, a kind without an extension (`ext_missing`), a required kind the pipeline does not build, a marker option the engine reads itself (`platform`, `name`, `release`, `app`, `disable`) or one with no usable value | no label, an extension without a dot, a kind both required and optional, a version file without a version source, two platforms with one label |
| CI template | a missing template; one that does not render or does not give YAML with either adapter, for every variant, every marker option value and with every disableable kind off | |
| Web | a binding with an unknown runtime, payload or parameter, a payload kind the platform does not publish | the runtime has no installed version, or it lacks the binding's component (with the database) |
| Store engines | a store that carries an unknown platform, installs a kind the platform does not publish, or runs it in a libretro core the platform does not declare | a store extension the platform does not publish |
| Feeds | an invalid feed configuration, a directory of a kind the platform does not publish | |
| Host settings | the CI settings, `platform_tooling` or `platform_web` naming an unknown platform, a CI entry without a builder, a template that needs an `exporter` the settings do not give | a platform the CI does not build here |
| Catalog (with the database) | softwares on an unknown platform, an `app` or `disabled_kinds` the platform no longer takes | release assets of kinds the platform does not publish |

`WarpEngine::Platform::IntegrityService#check` returns the same report to code; the
engine's own spec runs it on the builtin platforms, so a platform that breaks one of
these does not get released.

## CI

Every CI feature — serving pipeline configs, syncing repositories, triggering
builds, provisioning secrets — goes through **one adapter**. Woodpecker ships
with the engine as `WarpEngine::Ci::Woodpecker`, and it is the default:

```ruby
# nothing set: Woodpecker, configured from ENV, exactly as before
ci :woodpecker

# named explicitly (recommended — the host says what its CI is)
ci :woodpecker do
  url            ENV["WOODPECKER_URL"]
  api_token      ENV["WOODPECKER_API_TOKEN"]
  repo_owner     ENV["WOODPECKER_REPO_OWNER"]
  public_key_url "https://ci.example.org/api/signature/public-key"
  update_server  "https://catalog.example.org"
  tools          "registry.example/ci-tools:latest"   # every platform's, unless it names its own
  paint          cli: "https://forge.example.org/tools/warp-engine-toolbox/releases/download/v2.7.0/warpengine-paint.cjs"

  platform :godot,  builder: "registry.example/godot-builder:4.6"
  platform :phaser, builder: "registry.example/phaser-builder:latest",
                    web_shell: "https://example.org/phaser/index.html"
  platform :dos,    builder: "registry.example/dos-builder:latest", scm_release: true
end

# this host builds nothing: /api/ci/* answers 503, /build/config refuses,
# and the admin pipeline actions hide themselves
ci :none
```

A Woodpecker adapter takes `url`, `api_token`, `repo_owner`, `public_key` or
`public_key_url`, and `update_server`; `ci :gitlab` takes `url`, `api_token`,
`webhook_secret` and `update_server`. Settings left out come from ENV, as before.
A `platform` needs a `builder` and may name an `exporter`, `tools`, `web_shell`,
`bundle_id_prefix`, `scm_release` and its own `paint`. `paint cli: <url>` (and optionally `image:`, by default
`node:22-alpine`) turns on the Paint check of every platform with a graphics profile: the URL of the WarpEngine
Toolbox's `warpengine-paint.cjs`, pinned to a release. Any object with the adapter's methods
works as well: `ci MyCI::Adapter.new`. The block builds
`WarpEngine::Ci::Woodpecker::Adapter.new(url:, ..., platforms: { "godot" => { builder: ... } })`
into `config.ci_adapter`.

`GET /api/ci/repositories` and `GET /api/ci/repositories/:id/status` answer in camelCase
like every other endpoint (`repoOwner`, `repoName`, `repoId`, `lastPipelineStatus`,
`lastPipelineAt`, `softwareName`, `latestRun`), and each repository id appears under
one name only.

The engine's own code never names a provider: `WarpEngine.ci` is the adapter,
`WarpEngine::Ci::Repo` and `WarpEngine::Ci::Run` are what it hands back, and
`WarpEngine::Ci::ConnectionError` / `ApiError` / `NotConfigured` are what it
raises. A host with a different CI server implements this contract instead:

| Method | Purpose |
| --- | --- |
| `name` | provider label, shown in the admin |
| `configured?` | false keeps every CI feature inactive |
| `platforms` | which platforms `/build/config` can serve |
| `update_server` | server URL written into the generated pipeline; nil = the request's base_url |
| `repos`, `repo(id)` | `Ci::Repo` values for the repo sync |
| `activate_repo(id)`, `deactivate_repo(id)` | enable/disable a repository |
| `runs(repo_id, page:)`, `run(repo_id, number)` | `Ci::Run` values (`number` may be `"latest"`) |
| `trigger(repo_id, branch:)` | start a build, returns a `Ci::Run` |
| `secret_names(repo_id)`, `secret_set(repo_id, name:, value:)`, `secret_delete(repo_id, name)` | token provisioning |
| `verify_config_request(request)` | is this really the CI server calling |
| `config_marker(params)` | `{ platform:, name: }` from the request, or nil for "not ours" |
| `pipeline_config(platform:, name:, update_server:)` | the pipeline definition, or nil for an unknown platform |
| `config_response(platform:, config:)` | the body the CI server expects |

`CiRepository` records keep the provider-neutral `remote_repo_id` reader over the
historical `woodpecker_repo_id` column.

### Pipeline configs (the Woodpecker adapter)

WarpEngine can act as a [Woodpecker configuration extension](https://woodpecker-ci.org/docs/usage/extensions/configuration-extension):
instead of a copy-pasted `.woodpecker.yaml` in every game repo, the repo holds a
one-line marker and the engine serves the full per-platform pipeline
(version → build → upload → publish, calling `/build/upload` + `/build/publish`
with the `application_token` Woodpecker secret):

```yaml
# .woodpecker.yaml in a game repo
platform: godot
```

- `POST /build/config` — the extension endpoint Woodpecker calls on every
  pipeline start (httpsig/ed25519-signed request, verified against the
  adapter's `public_key` / `public_key_url`). Non-marker configs get a `204` so the
  repo's own YAML keeps running — opt-in migration, and putting a full
  pipeline back into the repo is the opt-out.
- `GET /build/config?platform=godot` — renders the same pipeline as a preview.

The adapter's `platforms` maps platform names to builder images
(`{ "godot" => { builder: "..." }, "c64" => { builder: ..., exporter: ... } }`);
`exporter` is a second image a template may run a step in — the c64, plus4 and c16
pipelines package the `.prg` into the browser player and the native players
there — and an empty map (default) disables the feature. `tools` is an optional
image for the helper steps (version, lint, minify, docs, upload, publish): without
it they run in `alpine` and install what they need first on every run (`apk add`
git, jq, curl, zip, lua5.4; `luarocks install` luacheck and ldoc for tic80 and love;
doxygen for the c64, plus4, c16 and dos docs); with
it they run in that image and install nothing, so it must already have those, with
Lua 5.4 as `lua`. Set the Woodpecker side with
`WOODPECKER_CONFIG_EXTENSION_ENDPOINT=https://your-host/build/config` (or
per-repo in Settings → Extensions).

Since 1.12 a platform has **one template for every CI**, in
`app/modules/ci/lib/platforms/<template>.yaml.erb` (`commodore` serves `c64`, `plus4` and
`c16`). It holds only the platform's own steps, in a CI-neutral form, and the
adapter's renderer (`Ci::Woodpecker::Renderer`, `Ci::Gitlab::Renderer`) writes them —
and the shared steps around them — in its YAML dialect:

```yaml
check:                               # optional: the check step's commands (none: no check step)
<%- if options["format"] == "clang-format" -%>
  - clang-format --dry-run -Werror $(find src -name '*.c')
<%- end -%>
steps:
  - name: build
    image: <%= builder %>            # the builder and exporter images are pulled on every run
    artifacts: [ "*.prg" ]           # what a GitLab job hands to the later stages
    environment: { KEY: value }
    commands:
      - acme -f cbm -o <%= name %>.prg main.asm
  - name: package
    release: true                    # only a release build runs it (on tags, when releases follow tags)
    image: <%= builder %>
    commands:
      - mkdir -p dist && zip -j dist/game.zip <%= name %>.prg
upload:                              # optional
  packages: [ jq ]                   # what the upload needs from apk without a tools image
  prepare: |                         # shell lines run before the upload
    cp dist/game.zip <%= name %>-$VERSION.zip
```

**Native targets** go through one shell function every template shares,
`warp_target` (`app/modules/ci/lib/scripts/pack.sh`, prepended to a step that calls
it). The template gets `targets`, a Hash of every native kind the pipeline builds
(`kind` with `built`, a `win_`, `linux_` or `mac_` kind, `cli_` ones too) to its
arguments, so the list of targets lives only in the platform's kinds:

```erb
<%- targets.each do |kind, args| -%>
warp_target <%= args %> go_build <%= GO.fetch(kind).join(" ") %>
<%- end -%>
```

`warp_target SUFFIX MODE FUNCTION ARGS…` makes the folder `<name>-<version>-<target>`
(`$PKG_DIR`), runs the function in it with errexit, adds the repo's `LICENSE` and
`README`, zips it with that one root folder (`zip`, or `python3 -m zipfile` where the
image has none) and removes the folder. When the function fails, a target whose kind is
`optional` is left out with a warning; a `required` or an `expected` one (built, but
neither required nor optional) fails the step. A template must not use `${…}`:
Woodpecker substitutes it before the shell runs.

Every command of the pipeline is the engine's own. The repository says which
platform it is and picks among the values the platform declares; it never names a
command, a script or a path, none of its own scripts (a Makefile, `package.json`
scripts, a `build.sh`) runs, and its **other** config files (`.woodpecker/*.yaml`)
do not run either: the generated pipeline is the whole response.

Keys of the marker besides `platform` and `name` are **options**. A platform declares
the ones it takes with `option`: a list of values (`option :media, values: %w[prg d64],
description: "…"`), or a pattern and a count for names
(`option :programs, pattern: /\A[A-Z0-9_]{1,8}\z/, list: 4, description: "…"`). Besides
them every platform takes `release` (unless it forces it), `app` (with variants) and
`disable`. Each option also has a `label:` (the short name a form shows) and a
`group:` (`build`, `check` or `release`: the part of the pipeline it changes, a form's
section); the platform description lists them with the values, so a developer tool
(the Toolbox's CI settings form) builds its form from the description alone. A key the
platform does not take, or a value it does not allow, is
refused: `POST /build/config` and `GET /build/config` answer `422` with the list of
`problems` (`Ci::InvalidMarker`), and the pipeline does not start. The platform
description lists the options for the developer tools.

| Platform | Option | Values | What the pipeline does |
| --- | --- | --- | --- |
| `c64`, `plus4`, `c16` | `build` | `acme` (default), `oscar64`, `cc65` (`c64`) | see *The `c64`, `plus4` and `c16` platforms* |
| `c64` | `optimize`, `outline`, `net`, `sources` | `0`–`3`, `size`; `on`; `ip65`; up to 4 folders | Oscar64 `-O…`, `-Oo`; cc65 links ip65; more C source folders |
| `c64`, `plus4`, `c16` | `programs` | up to 48 folders | ACME, Oscar64: one more PRG a folder, onto the disk with `media: d64` |
| `c64`, `plus4`, `c16` | `media` | `prg` (default), `d64` | `cc1541` writes the disk around the program (and the `programs`) |
| `c64` | `format` | `clang-format` | check: `clang-format --dry-run -Werror` over `src/` and `test/` |
| `c64` | `test` | `host`, `all` | check: the tests by the layout convention (below) |
| `dos` | `programs` | 1–4 upper-case 8.3 names | the executables `dos-build` builds |
| `dos` | `format`, `test` | `clang-format`; `host` | check: the code style; the unit tests on the host |
| `phaser` | `bundler` | `none` (default), `vite` | `src/*.js` joined, or `vite build` |
| `electron` | `entry` | `js` (default), `tsc` | none, or `tsc` + esbuild bundles |
| `phaser`, `electron` | `typecheck`, `lint` | `tsc`; `eslint` | check: `tsc --noEmit`; `eslint .` |
| `golang`, `ebitengine` | `lint` | `go-vet` | check: `go vet ./...` |

npm packages are always installed with `npm ci --ignore-scripts`, and
electron-builder runs from a copy of the app's `build` config without its hooks
(`afterPack` and the like), `extends` and native rebuilds.

#### Steps every pipeline shares

The engine adds these steps to every template it renders, so no template carries them.
Their shell scripts are plain `sh` files, linted by shellcheck: `app/modules/ci/lib/scripts/`
(`version`, `upload`, `publish`, `tag`, `release_files`) and each adapter's `scripts/`
(`scm.sh` — the SCM's tag API — and `release.sh`).

- **`version`**, first. The version comes from the source — `we.metadata.json`'s
  `version`, or the `-- version:` line of the Lua header on tic80 (a registered
  platform names its own with `version_source:`) — and on a tag from the tag too: a
  version tag (`v1.2.3` or `1.2.3`) has to match the source, and is the version where
  the source names none. Off the repo's default branch (`CI_REPO_DEFAULT_BRANCH`,
  `CI_DEFAULT_BRANCH`; `main` or `master` where the CI names none) it becomes
  `dev-<version>-<branch>`, and on a `dev-<branch>` tag likewise; with no version at
  all the build is `dev-<commit>`, which is never the latest. It writes `.version`,
  which every later step reads.
- **`paint`**, when the host names a `paint` CLI and the platform has a graphics profile:
  `warpengine-paint check` (`scripts/paint.sh`) fails the build when a committed graphics export
  (`gfx/*`, a TIC-80 cart's tile and map sections, `assets/*.png`) is not what WarpEngine Paint
  writes from its `.aseprite` source, or a source still needs an answer. A repository without
  `.aseprite` sources passes without downloading anything.
- **`check`**, in the builder image, when the marker turns a check on: the
  template's `check` commands (the options above). Without one there is no check step.
- **`upload`** and **`publish`**, after the platform's steps, generated from the
  platform's kinds: the upload sends `<name>-<version>` plus the suffix of every kind
  the pipeline always builds (a required kind, or one declared `always: true`) and of
  `we.metadata.json` — failing when one is missing — and every other kind the platform
  accepts when the build made it; `publish` then calls `/build/publish`.
- **`tag`**, after a push (see below), unless the marker says `release: push`.
- **`release`**, last, only with `scm_release: true` in the platform's entry, and
  only on a version tag (a `dev-` tag makes none): the SCM release of the tag, named `<title> <tag>`, with
  `RELEASE_NOTES.md` as its text. It attaches the files a build listed in
  `.release-assets`, or else the ones the upload step uploaded (`<name>-<version>.*`
  and `<name>-<version>-*`, without the metadata). On Woodpecker it is a Gitea or
  Forgejo release made with the `gitea_token` secret; on GitLab a GitLab release whose
  files are in the project's generic package registry, made with the job token.

The `upload`, `publish` and `release` steps, and a template step with `release: true`
(the `dos` and store-engine `package`), run on tags only when releases follow tags.
Every other template step, native packaging included, runs on every build, so a push
finds a broken target before the tag does.

#### When a pipeline publishes: tags

A generated pipeline builds on every event; the release steps (`upload`, `publish`,
`release` and a template's `release: true` steps) run on tags only — Woodpecker `when: event: tag`, GitLab
`rules: if: $CI_COMMIT_TAG`. Nobody has to make the tags: the `tag` step, after
every push build, makes them from the version.

- **A new version** gets its tag: `we.metadata.json` says `1.2.0` and there is no
  `v1.2.0` yet, so the step tags the pushed commit `v1.2.0`, and that tag's pipeline
  releases it. Raising the version in the source is the whole release.
- **A version tagged already** releases nothing: a push that leaves the version as
  it is only builds.
- **A dev build** (`dev-<version>-<branch>` off the default branch, `dev-<commit>`
  with no version) moves the branch's `dev-<branch>` tag onto the pushed commit, so
  every push releases the branch's newest dev build. A dev tag makes no SCM release.

Generated Woodpecker pipelines start on every event but `release` (a workflow
`when`, left out where a template has its own): moving a dev tag makes the SCM
send a release event as well, which would build the same commit twice.

A tag made by hand works as before, and the step leaves it alone. The step needs a
token that may write tags: on Woodpecker the `gitea_token` secret (a Gitea or
Forgejo token with repository write access; a global or organization secret serves
every repo), on GitLab a `TAG_TOKEN` CI/CD variable (an access token with the `api`
scope), as the job token cannot write tags.

A marker with `release: push` goes back to the way before 1.9 for that repo: it
uploads and publishes on every push and makes no tags.

```yaml
platform: godot
release: push
```

A platform may say it releases from tags only (`release_rule "tag"` in its service);
then a marker cannot turn that off. `dos` is such a platform.

#### Values a template takes from the host

A platform's entry may carry values that differ from host to host; the templates
hold no host's addresses:

- `web_shell:` — the ebitengine and phaser browser builds wrap the game in an
  `index.html` page. With a URL here the pipeline downloads it (and fails when it
  cannot); without one it takes the repo's own `web/index.html`, and
  ebitengine generates a minimal page where the repo has none.
- `bundle_id_prefix:` — the LÖVE macOS app's bundle id is `<prefix>.<name>`
  (default `org.warpengine`).

```ruby
platforms: {
  "ebitengine" => { builder: "registry.example/ebitengine-builder:1", web_shell: "https://example.org/ebitengine/index.html" },
  "love" => { builder: "registry.example/love-builder:1", bundle_id_prefix: "com.example" }
}
```

#### The `c64`, `plus4` and `c16` platforms

The pipeline builds `<name>.prg` with a fixed command; the marker picks the
toolchain, never the command, and the repo's Makefile is not run:

| `build:` | Command |
|---|---|
| `acme` (default) | `acme -f cbm -o <name>.prg main.asm` |
| `oscar64` (c64) | `oscar64 -tm=c64 [-O…] -i=src -o=<name>.prg` over every `src/**/*.c` |
| `cc65` (c64) | `cl65 -t c64 -O -I src -o <name>.prg` over every `src/**/*.c` and `*.s` |

The C toolchains leave out every `host/` folder under `src/`: code that only runs
on the development machine (test stubs, host drivers) goes there. Oscar64 takes
`optimize: 0|1|2|3|size` (`-O0`…`-O3`, `-Os`; the compiler's default without it)
and `outline: on` (`-Oo`). cc65 takes `net: ip65`, which links the builder
image's ip65 (TCP/IP stack and C64 drivers, `/usr/local/share/ip65`). A cc65
program sets its C stack size in an `.s` file under `src/`
(`.export __STACKSIZE__ : absolute = $0600`). `sources:` lists up to four more folders of C
sources (relative paths, such as a library pulled into `lib/`): each is built
like `src/`, put on the include path (`-i=` / `-I`) and into the tests, its
`platform/c64/` and `host/` folders split the same way (`sources: lib/kit/core`).
With ACME and Oscar64, `programs:` lists up to four folders of more files for the
same disk, each built as `<folder>.prg`. ACME assembles the folder's `main.asm`
from the repository's root (`programs: english magyar` → `acme -f cbm -o
english.prg english/main.asm`), so a file of texts or a level is a program too;
its `* =` is the address it is loaded to. Oscar64 builds the folder's own C files,
`src/` without `src/main.c` and `src/app/`, and the `sources` folders (it keeps only
what the program calls), with the folder on the include path and under the format
check. With `media: d64` they go onto the disk after the main program, under the
folder's name (`programs: pxsend` → `"PXSEND"`); a program loads another file
with the KERNAL's `LOAD` from the disk it was loaded from.
WE64 is built this way:

```yaml
platform: c64
build: cc65
net: ip65
```

The `exporter` image packages the players. Its contract is one command,
`commodore-pack <c64|plus4|c16> <name> <version>`, run in the workspace next to
`<name>-<version>.prg` and `we.metadata.json`, which writes the `-linux-x64.zip`,
`-win-x64.zip` and `-mac-arm64.zip` players (the `build/c64-tools`
`player.Dockerfile` is one such image). Only the PRG is required: a program without
the players still publishes, and only the players that were built are uploaded. On
the web a C64, Plus/4 or C16 release plays in the EmulatorJS runtime (see *Runtimes*),
so the platforms take no `html` build.

The C16 is the Plus/4's TED machine with 16 KB of RAM. It runs on the same
libretro core, `vice_xplus4`, which its web binding starts with the core option
`vice_plus4_model: C16 PAL`; the native players set yapeSDL's RAM to 16 KB
(`RamMask = 3fff` in `yape.conf`, the Plus/4 players write `ffff`). It shares the
`plus4` graphics profile and builds with ACME only. The web player starts both with
`vice_drive_true_emulation: disabled`: with the true drive emulation on, that core
finds no file on a `.d64`. The virtual drive that leaves is the core's only while it
autostarts the disk, so the binding's `later_options` turn it on for good afterwards:
a program may load more files from its disk as it runs. On the `c64` they start the disk
through the virtual drive too, in seconds instead of minutes; the core then returns to the
true drive emulation, and `vice_autoloadwarp` speeds up what the program loads later.

A program too big for one PRG ships on a disk: with `media: d64` the build step
writes `<name>.d64` around the program with `cc1541` (disk and file name: the
first 16 characters of the name), and the `.d64` is the release's `package` in
place of the PRG. Everything else is the same: `commodore-pack` puts the disk
next to the players, and EmulatorJS autostarts it. A flat directory of `.PRG`
files leaves such a title out.

```yaml
platform: c64
media: d64
```

The tests follow the layout, so the marker only says `test: host` or `test: all`:

- **host tests** (`host` and `all`): every `test/*_test.c` is one program with its own
  `main`, built with `cc -std=c99 -Wall -Wextra -Werror -O1 -DHOST_TEST -Isrc -Itest`
  (with `--gc-sections`) from the test, every `test/support/**/*.c`, and every
  `src/**/*.c` except `src/main.c`, `src/app/` and `src/platform/<machine>/` (the
  hardware layer; its host side lives in `host/` folders, which are linked). It runs from
  the repository's root with `TEST_ROOT` set to an empty folder; exit 0 passes.
- **emulator tests** (`all`): every `test/*_sim.c` runs on Oscar64's 6502 emulator
  (`oscar64 -tm=<machine> -O1 -dNOFLOAT -dNOLONG -dSIM_TEST -i=src -i=test -e`), with
  every `test/sim/**/*.c` and the same sources without the `host/` folders.

`format: clang-format` checks every `.c` and `.h` under `src/` and `test/` with the
builder image's pinned clang-format and the repository's `.clang-format`.

A repo with C sources under `src/` (Oscar64, cc65) also gets the docs of every
release: the `docs` step runs Doxygen over `src/` with `README.md` as the main
page and the source browser on, and uploads `<name>-<version>-docs.zip`, which
the catalog opens like the docs of a TIC-80 cart. The comments may stay plain
`/* */` ones: a filter reads the first comment of a file as its description and
a comment above a declaration as its documentation. A `Doxyfile` in the repo is
read first, so it can add to the settings. An assembly-only repo builds no docs;
the kind is optional, so nothing is missing.

#### The `dos` platform

DOS programs (with an optional Win32 build) are published like games, from a
tag. Like every other platform, the repo holds a `platform: dos` marker and a
`we.metadata.json`; the steps are commands of the builder image (`build/dos-tools`,
`git.teletypegames.org/build/dos-builder`): `dos-check`, `dos-build` and
`dos-test` on every event, `dos-pack` on a tag (it lists the release zips and
executables in `.release-assets` for the shared release step). The commands are fixed and
run nothing of the repo's: the repo's side of the contract is the layout of `SOURCE/`
and the `dos` block of `we.metadata.json`. The marker passes `programs` (`PROGRAMS`, the
executables; without it the `.EXE` files of the `dos` block), `format` and `test`
(`FORMAT`, `TEST`) to them:

- `dos-build` builds every program from `SOURCE/main_<name>.cpp` (or `.c`; `SOURCE/main.cpp`
  for a single program) and a library of every other source under `SOURCE/` (vendored
  upper-case folders, `build/`, `lib/tools/`, `test/` and `host/` left out; `win32/` for
  DOS, `dos/` for Win32), with fixed Open Watcom flags: a 16-bit large-model DOS program,
  or a Win32 console program for a name ending in `W`. `SOURCE/MTCP` is built with a fixed
  mTCP recipe and `SOURCE/STACK.CFG`.
- `dos-check` runs clang-format `--dry-run -Werror` over `SOURCE/` (`format: clang-format`)
  and builds and runs the host unit tests, `SOURCE/test/unit/*.cpp` with every source but the
  `dos/`, `win32/` and `watcom/` folders (`test: host`).
- `dos-test` does nothing: the DOSBox and Wine end-to-end tests run by hand.

The `build/dos-tools` README has the full rules. The `dos` block of `we.metadata.json` says
what a release holds:

```json
{ "name": "we-dos", "title": "WEDOS", "category": "tool",
  "dos": { "folder": "WEDOS",
           "files": ["WEDOS.EXE", "WEDOS.CFG", "README.md", "LICENSE"],
           "settings": ["WEDOS.CFG"],
           "store_name": "WEDOS Store", "store_description": "…",
           "win32_folder": "WEDOSW",
           "win32_files": ["WEDOSW.EXE", "WEDOS.CFG", "README.md", "LICENSE"],
           "win32_store_name": "…", "win32_store_description": "…" } }
```

`settings` go into the release zip but not into a store update, so an update never
overwrites an installed program's configuration. The uploaded metadata keeps the `dos`
block: a `folders` directory (see *Directories*) reads the folder, the settings and the store
text from it.

The version is the tag without its `v`. The folder zip becomes the `package`
(`we-dos-0.6.0.zip`) and the Win32 one the `win_x86` asset
(`we-dos-0.6.0-win-x86.zip`), byte for byte the files of the SCM release.
DOS releases are download only.

Every release gets its docs too: the `docs` step runs Doxygen over the C++ under
`SOURCE/` (`*.cpp`, `*.h`) the way the c64 step reads `src/`, with `README.md` as the
main page, and uploads `<name>-<version>-docs.zip`. Plain `/* */` comments are read
as documentation; vendored libraries with upper-case file names (mTCP's `*.H`) are
left out by the patterns. The kind is optional.

#### The `electron` platform

Desktop apps written with [Electron](https://www.electronjs.org): a client config, a
launcher, a tool, or an HTML game that wants a window of its own. The repo is an ordinary
Electron project with `electron-builder` in its `devDependencies`, plus the
`platform: electron` marker and a `we.metadata.json`. The version comes from `package.json`.

The builder image (`git.teletypegames.org/build/electron-builder`, `electronuserland/builder:22-wine`
unchanged) runs one `binaries` step: `npm ci --ignore-scripts`; with `entry: tsc`,
`tsc -p tsconfig.build.json` for the main process and esbuild bundles of
`src/preload/preload.ts` (node, CommonJS, `electron` external, to
`build/preload/preload.js`) and `src/renderer/main.ts` (browser, IIFE, to
`build/renderer/app.js`), with the HTML and CSS of `src/renderer` copied next to them;
then, without the app's build hooks,

- `electron-builder --linux AppImage --x64`: the AppImage is the required `linux_x64`
  (`<name>-<version>-linux-x64.zip`);
- `electron-builder --win nsis --x64` through Wine: the installer is the optional
  `win_x64`.

A semver build version is written into the app (`extraMetadata.version`); a development
build keeps `package.json`'s. macOS (`mac_x64`, `mac_arm64`) is expected but not built:
Apple's signing needs a Mac, so a macOS package is built there and uploaded with
`/build/upload` like any other asset. Electron releases are download only, with no web
build to play.

The Windows installer needs an x86_64 CI agent: Wine does not start in an emulated amd64
container on an Apple Silicon machine (16 KB memory pages). There the optional `win_x64`
is left out with a warning, so the rest of the release still goes out.

A `docs` step gives every release its docs: after `npm ci` it runs a pinned
[TypeDoc](https://typedoc.org) through `npx` over the TypeScript under `src/` with the
app's `tsconfig.json`, `README.md` as the front page and the title and version on the
pages, and uploads `<name>-<version>-docs.zip`. A `typedoc.json` in the repo takes over
the other settings. Without TypeScript sources there are no docs; the kind is optional.

#### Docs of the `love`, `phaser` and `godot` platforms

Each gives every release its source docs in a `docs` step, the kind optional on each:

- **love**: [LDoc](https://github.com/lunarmodules/ldoc) over every `*.lua` of the repo
  (`bin/`, `dist/` and dot folders left out). Plain `--` comments are read as
  documentation: the first comment block of a file describes the module, a block right
  above a function documents it, and `---` comments stay as they are. Every function is
  listed, local ones and those with no comment too. A `config.ld` in the repo takes over
  the settings. The step runs in the `tools` image, or installs LDoc in `alpine`.
- **phaser**: the same pinned TypeDoc as the electron docs, in the builder image after
  `npm ci` when there is a `package.json`. A bundled TypeScript project uses its
  `tsconfig.json`; a plain JavaScript one gets a temporary one with `allowJs`, and the
  globals of its script files are listed too.
- **godot**: Godot's own doctool (`--gdscript-docs`) writes the class reference of every
  script, from a copy of the project in which the plain `#` comment block right above a
  declaration becomes a `##` doc comment; a GDScript run by Godot turns it into HTML: an
  index of the scripts and a page each with its members, methods, signals and constants.

Each uploads `<name>-<version>-docs.zip`; a repo without sources for its tool gets no
docs and nothing fails.

#### The `golang` platform

Programs written in [Go](https://go.dev), in two variants the marker picks with `app:`
(stored on the software as its `app`):

```yaml
platform: golang
app: cli          # the default; or app: gui
```

- `cli`: a command-line program. The pipeline cross-compiles the main package at the
  repository root with `CGO_ENABLED=0` for `cli_linux_x64` (required), `cli_win_x64`,
  `cli_linux_arm64`, `cli_mac_x64` and `cli_mac_arm64` (`<name>-<version>-linux-x64-cli.zip`
  and so on); a target that does not compile is left out with a warning. These kinds are
  *download only* (`launch: false` on their assets in the catalog): a client installs
  them but never starts them.
- `gui`: a desktop program (e.g. [Gio](https://gioui.org)). `linux_x64` (required, cgo),
  `win_x64` (without cgo, `-H=windowsgui`) and `linux_arm64` (cgo with the aarch64 cross
  gcc) are built as the usual launchable native kinds; `html` is built from a
  `GOOS=js GOARCH=wasm` build when the program compiles to it (with `web/index.html`, or
  a generated page); `mac_x64` and `mac_arm64` are uploaded by hand.

Each zip holds one root folder (`<name>-<version>-<target>`, `-cli` at the end for the
cli kinds) with the binary, `README.md` and `LICENSE`. The version is `we.metadata.json`'s.

#### Go docs (`golang` and `ebitengine`)

Every release of a Go program gets its docs as well: the `docs` step runs
[doc2go](https://abhinav.github.io/doc2go/) in the builder image over every package of
the module, with the version on the pages, and uploads `<name>-<version>-docs.zip`,
which the catalog opens like the docs of a TIC-80 cart. doc2go leaves `package main`
out, so the step reads a copy of the sources in which the root package is named after
the module; like every Go doc, the pages show the package comments and the exported
names with their doc comments. The builder's own `doc2go` is used when it has one,
otherwise the step installs a pinned version with `go install` (the Go of the builder
reads the module). The kind is optional: a build without docs misses nothing.

### Turning kinds off

A software can turn off the asset kinds that do not work for it — say a C64 program
that needs network hardware no emulator has. The names are the kinds its platform
does not require, `web` for the web play (in a runtime, or from the `html`
build), and `stores` for the store engines (RetroArch, Batocera, see *Store
engines*) where they carry the platform; `GET /build/platforms/<name>` lists them
under the `disable` option. A
disabled kind is not built and not uploaded by the pipeline, a release is not
expected to have it (asset coverage, build checks), the catalog leaves it out also
of the releases published before, and with `web` the software plays nowhere on the
web (no `playUrl`, no `players`, `/play` answers 404). The catalog tells the list
on the software as `disabledKinds` (WECP `api: 5`), and a store engine (we-core
1.7.0 and later) skips a software whose list has `stores`.

The assets of a disabled kind go from the releases published before as well: the
publish that stores the list soft-deletes them and removes their files, and
`rake warp_engine:releases:purge_disabled` (`NAME=` for one software, `DRY_RUN=1`
to list only) does the same after a change made in the admin or from code.

From the repository, in the marker (names separated by spaces or commas, or a YAML
list); the publish stores them on the software, so they hold until the marker
changes:

```yaml
platform: c64
build: oscar64
disable: web win_x64 linux_x64 mac_arm64
```

From code, the admin (the *Disabled kinds* boxes of a software) or the Admin API
(`disabledKinds` of `PATCH /api/admin/v2/softwares/:id`):

```ruby
WarpEngine::Catalog::Software.find_by!(name: "ttg-gate-64").update!(disabled_kinds: %w[web win_x64 linux_x64 mac_arm64])
WarpEngine::Platform.for(software)          # the platform without them
WarpEngine::Platform.find!("c64").without("web win_x64").expected_kinds # => ["package", "docs", "linux_x64", "mac_arm64"]
```

A required kind (the C64 `package`) cannot be turned off. A marker without the
`disable` key leaves what the software has, so a setting made in the admin holds
until the marker names the kinds itself.

### Platforms of your own

The built-in platforms are the gem's; a host adds its own in the initializer, with the
same DSL the built-in ones are declared with (`WarpEngine::Platform::Builder`):

```ruby
register_platform "amiga" do
  label "Amiga"
  kind :package, ext: ".adf", required: true   # a publish fails without it
  kind :html                                      # built when the pipeline can
  kind :mac_arm64, built: false                   # accepted, uploaded by hand
  metadata :json                                  # or :lua, or a callable taking the upload
  release_rule :tag                               # optional: releases follow tags only
  version_source "cat VERSION"                    # default: metadata.json's version
  ci template: Rails.root.join("ci/amiga.yaml.erb"), machine: "a500"
end
```

The kinds are the `WarpEngine::AssetKinds` (`package`, `source`, `html`, `docs`,
`win_x64`, …; the old name `cartridge` is still read as `package`): each knows its upload name (`<name>-<version>-win-x64.zip`) and whether
the engine unpacks it (`html`, `docs`), so a platform only says which ones it has.
A platform whose software comes in kinds of program declares a `variant` for each,
with the kinds of its own next to the shared ones; the software's `app` (the
`app:` marker option, sent with the publish) picks one, and the first variant, or the
one marked `default: true`, is the default:

```ruby
register_platform "amiga" do
  kind :docs                                     # every variant
  variant(:game, default: true) { kind :package, ext: ".adf", required: true }
  variant(:tool) { kind :cli_linux_x64, required: true }
end
```

`WarpEngine::Platform.for(software)` is the platform of a software for its variant.
A kind without a suffix of its own may take a list of extensions, the preferred first
(`kind :package, ext: %w[.prg .d64]`): a release then carries one of them, the first
the upload has.
`ci template:` is a CI-neutral template (see *Pipeline configs*; the keyword arguments
after it are extra template variables), and `directory_folder` takes a callable
`(metadata, kind)` for a `folders` directory (see *Directories*).

A platform names the files a project of it holds besides the ones every project has
(`we.metadata.json`, the CI marker), so the developer tools can check a project
without knowing the platform. `need` is `:required` (default), `:recommended` or
`:optional`; a folder ends in `/`, a `*` in the last segment matches any name, a list of paths
is one file the project has at any of them; `when:`
limits a file to the marker values that ask for it, by option name, `nil` standing for
an option the marker does not set (the options must be declared on the platform):

```ruby
register_platform "amiga" do
  option :build, values: %w[vasm vbcc], description: "vasm (default): main.s; vbcc: src/**/*.c"
  file "main.s", when: { build: [ nil, "vasm" ] }, why: "the program vasm assembles"
  file "src/", when: { build: %w[vbcc] }, why: "the C sources vbcc builds"
  file "README.md", need: :recommended, why: "what the catalog page links to"
end
```

From then on `amiga` is a platform like the others: a software may be on it, a publish
runs the engine's publish steps (`WarpEngine::Publish`: collect the assets, read the
metadata, record the catalog), the admin lists it, every CI adapter renders its
template with the shared steps around it, and a directory may serve it. The CI adapter
still needs an entry for it under `platforms:`, as every platform does. A host may
also register a built-in name to replace that platform.

The pre-1.12 form — `register_platform "amiga", service: "AmigaPlatform",
built_kinds: [...], templates: { woodpecker: ... }` with a service class including
`WarpEngine::Publish::Updatable` and the `Builds::Build*` modules — still works and
is deprecated: the service's declarations become a definition, its `update` publishes
through `WarpEngine::Publish`, and its adapter-specific template is still rendered
with the shared steps around it.

### Platform descriptions for developer tools

An editor extension or a scaffolder learns the platforms from the engine instead of
knowing them itself. Three public endpoints describe them:

| Endpoint | Answer |
|---|---|
| `GET /build/platforms` | `{ "platforms": [ ... ] }`, one description per platform |
| `GET /build/platforms/:name` | one description, 404 for an unknown platform |
| `GET /build/platforms/:name/metadata-schema` | the JSON Schema (2020-12) of the platform's metadata |

A description holds the platform's `kinds` (with the upload name, every name it may have
in `uploads`, `required`, `optional`,
`built`, `always`), its `metadata` (`format` `json`, `lua` or `custom`, the `file` a developer
edits and the keys a publish reads), where the `version` comes from, the forced
`releaseRule`, the enabled `web` bindings with their runtime parameters, the `ci` side
(adapter, the marker file and its content, the builder image, whether the adapter builds
it), the marker `options` (`name`, `values`, `description`), the host's `tooling`, the
`graphics` profile of WarpEngine Paint (`null` where Paint is off; see below) and the
project `files` of the platform (`path`, `alternatives`, `folder`, `need`, `why` and `when`, the marker
values that ask for it; see *Platforms of your own*).

The schema has every key `MetadataReader` reads (a `license` is an SPDX id or
expression: `MIT`, not `MIT License`), `version` where the pipeline reads it
from `we.metadata.json`, the known categories as examples, the directory-name rules and the `web`
section with the platform's binding keys and parameters.

`tooling` is free-form, what the host wants its developers' tools to know — where the
project template is, a demo, documentation:

```ruby
WarpEngine.configure do
  platform_tooling :c64, template: "https://git.example/build/c64-tools",
                         demo: "https://git.example/demos/c64-demo"
end
```

### Graphics profiles (WarpEngine Paint)

WarpEngine Paint, the sprite editor of the WarpEngine Toolbox, knows nothing of a platform's
graphics itself: the engine describes them. A profile is declared once with a small DSL —
the palettes, the canvases a new sprite starts from (size, pixel ratio, color limits, per-cell
rules), the free size besides them, and the parameters of the encoders that export a sprite
for the platform. The builtin profiles are one file each in `app/modules/platform/lib/graphics/`:

```ruby
WarpEngine::Platform.graphics :c64 do
  palette :pepto, "Pepto", fixed: true, colors: %w[000000 ffffff 68372b ...]   # the first is the default
  preset :sprite_hires,      "Sprite (hires)",      size: [ 24, 21 ], colors: 2, transparent: true, export: :sprite_hires
  preset :sprite_multicolor, "Sprite (multicolor)", size: [ 12, 21 ], ratio: [ 2, 1 ], colors: 4, transparent: true,
                             slots: %i[transparent shared_d025 own_d027 shared_d026], export: :sprite_multicolor
  preset :bitmap_multicolor, "Bitmap (Koala)", size: [ 160, 200 ], ratio: [ 2, 1 ],
                             cell: { size: [ 4, 8 ], colors: 4, global: 1 }, export: :koala
  export :sprite_hires, bpp: 1, order: :msb, layout: :rows, pad_to: 64, wrappers: %i[bin acme c], dir: "gfx"
end
```

| DSL | What it sets |
|---|---|
| `palette key, label, colors:, fixed:` | a palette (`rrggbb`, the transparent entry left out: Paint puts it at index 0); `fixed: true` for hardware colors the user cannot edit |
| `preset key, label, size:, export:, ratio:, colors:, transparent:, slots:, cell:` | a canvas *New Sprite…* offers; `colors` the most colors on the canvas, `slots` the hardware color slots in bit-pattern order, `cell` the per-cell limit (`size`, `colors`, `global`: the colors every cell shares) |
| `free_size max: [w, h]` | any size up to `max` besides the presets |
| `export key, **params` | the encoder parameters (`bpp`, `order`, `layout`: `:rows` or `[:tiles, w, h]`, `pad_to`, `index_offset`, `transparent_as`, `encoder`, `wrappers`, `dir`, `format`, …), handed to the tools as camelCase JSON |

**Paint is off unless a platform names a profile.** One line in the platform's definition turns
it on — `graphics :c64`, or for an engine with its own animation data
`graphics :modern, meta: :godot_tres` (`aseprite_json`, `godot_tres`, `love_lua`). A profile that
no platform names turns nothing on, so it can be written before it goes live. The builtin
platforms with Paint are `tic80`, `c64`, `plus4` and `c16` (the 128 TED colors; character sets and attribute bitmaps,
`encoder: :ted_attributes`), `dos` (the VGA palette, 5:6 pixels, linear 8-bit with a `.pal`,
`encoder: :vga_linear`) and, with the `modern` profile, `phaser`, `electron`,
`ebitengine` (Aseprite JSON), `godot` (`SpriteFrames` `.tres`) and `love` (a Lua module). A host declares a profile the same way and names it in
its own `register_platform` block. `rake warp_engine:platforms:check` reports a profile that is not
declared, a color that is not `rrggbb`, a preset that writes an export the profile lacks or allows
more colors than the palette has, slots that do not match the colors, and an unknown `meta`.

### Checking a publish before the push

`POST /build/check` (a JSON body: `platform`, `metadata`, optional `version` and
`kinds`) answers what the CI's publish would refuse, writing nothing:

```json
{ "ok": false, "problems": [ { "field": "directory_name", "message": "RABBIT is taken on the C64 directory", "level": "error" } ] }
```

It checks the required keys, keys a publish does not read, the directory name, a stale
version, software ownership (with a bearer token), the `web` section and the kinds
the build would upload. An `error` would fail the publish, a `warning` would pass.

### Which commit a release came from

The publish step sends `CI_COMMIT_SHA` as `commit`; the release keeps it as
`commitSha` (Admin API, filterable on `GET /softwares/:id/releases?commitSha=`), and a
pipeline run reports its `commit`, `event` and `ref`, so a tool can tie the HEAD of a
working copy to its run and its release.

### Starting a software in one step (scaffold)

`POST /api/admin/v2/softwares/scaffold` (scope `admin:write`; body `name`, `title`,
`platform`, optional `app` (the variant of a platform that has them), `category`,
`description`, `license` and `forkOf`) does what starting a game takes:

1. an empty repository on the SCM, in the configured organisation;
2. CI for it (`activate_scm_repo`) and its `CiRepository`, linked to the software;
3. a draft `Software` (status `development`) owned by the caller, with the repository as its source;
4. an application token with `update` + `upload`, written into the CI repository's
   `application_token` secret;
5. the `warp_engine.scaffold` notification (`software`, `repo`, `ci_repository`), where a host
   hangs its own integrations (an issue tracker project, a wiki page, an asset collection).

It answers the software, the repository URLs, the CI repository id (`ciRepositoryId`) and `warnings` for the steps
that did not go through (no CI, a refused secret). The project files are the tool's
business: it pushes them into the new repository, and the first push builds.

The SCM is a seam like the others; without one, scaffolding answers 409:

```ruby
WarpEngine.configure do
  scm :gitea, url: "https://git.example", token: ENV["GITEA_API_TOKEN"], owner: "games"
end
```

The Gitea adapter (Forgejo answers the same API) needs a token that may create
repositories in `owner`.

### Playing a local build

`GET /play-preview/:platform(/:binding)?payload=message` renders the platform's runtime page
for a build that is not in the catalog yet, with the runtime version new releases get;
`params` (JSON, a metadata's `web.params`), `title`, `start` and `category` are optional
(without `category` a joystick player starts on the joystick). The page fetches
no build: it posts `{ type: "warpengine.ready" }` to its parent and plays the file posted back
to it — by its parent, or by a script of the page itself posting to its own window — as
`{ type: "warpengine.payload", name, data }` (`data` an `ArrayBuffer` or typed array).

A developer's tool serves the page itself, with the build: the WarpEngine Toolbox fetches it,
serves the runtime files from a local proxy and runs it in its panel or a local browser tab.
A public page could not fetch the build from the developer's machine (browsers block it).

### Release channels

A release is on a channel its version names (`WarpEngine::Catalog::ReleaseChannel`), never set by hand:

| Channel | Version | Who gets it |
|---|---|---|
| `stable` | `1.2.0` | everyone: the catalog's latest release, the feeds (directories, Assembly64) |
| `beta` | `1.3.0-beta.1`, `1.0-alpha`, `2.0.0-rc.2` | listed; the latest only for a caller asking `GET /api/software?channel=beta` |
| `dev` | `dev-1.3.0-feature-x`, `dev-3fb3ed8` (the CI's builds off the default branch) | never listed nor the latest; its own `/play/` and `/file/` links and the Admin API (`channel` filter) |

Every release in the catalog API and the Admin API carries its `channel`. A pre-release goes out the
usual way: put the version (`1.3.0-beta.1`) in the source and push, or tag `v1.3.0-beta.1`.

**Development builds** pile up, one per branch and version. `WarpEngine::Publish::DevReleasePruneJob`
removes the ones superseded on their branch and the ones not updated for `dev_release_ttl_days`
(default 30), assets and release folder included. The newest build of a branch in
`dev_release_keep_branches` stays whatever its age — a long-lived working branch such as
`develop`:

```ruby
WarpEngine.configure do |config|
  config.dev_release_ttl_days = 30
  config.dev_release_keep_branches = %w[develop]
end
```

The engine does not schedule the job; run it with your job backend, e.g. a Solid Queue recurring
task in `config/recurring.yml`:

```yaml
production:
  prune_dev_releases:
    class: WarpEngine::Publish::DevReleasePruneJob
    schedule: every day at 4am
```

`rake warp_engine:releases:prune_dev` does the same by hand (`TTL_DAYS` overrides the setting,
`DRY_RUN=1` only lists).

**Pull request previews.** With an SCM configured, the publish of a development build adds a
comment to the open pull request of its branch (the software's CI repository names the git repository):
the version, the commit, the play link and every download. The next build of the branch changes
the same comment. The SCM token needs the `write:issue` scope for it; without it the job logs
the refusal and the publish goes on.

### CI management (the Woodpecker adapter)

Beyond serving pipeline configs, the adapter drives the Woodpecker REST API
itself. Give it a `url` and an `api_token` — with either missing, `configured?`
is false, every management feature stays inactive and the admin pages hide
themselves.

What it unlocks (all surfaced in the admin):

- **Repo sync** (*CI Repositories → Sync from …*): mirrors the provider's
  repo list into `CiRepository` records, auto-matching each repo to a catalog
  `Software` by name; repos that disappear from Woodpecker are deactivated.
  Platform and software links are editable by hand afterwards.
- **Pipeline history**: each entry on the *CI Repositories* page lists its recent
  runs with a manual *Trigger* action; the newest run refreshes the cached
  last-pipeline status shown on the CI Repositories index. The software's admin
  page links to its CI repository from the Quick Links sidebar.
- **Secret provisioning**: database application tokens are pushed to the
  repos as the `application_token` CI secret — creating a token
  provisions it to its owner's repos (unrestricted tokens to all active
  repos), deleting a token removes the secret, and *Rotate* creates a
  replacement token, provisions it everywhere and revokes the old one in a
  single step.

The API token must belong to a Woodpecker **instance admin** — listing the
server's repos is an admin-only endpoint (anything less yields
`403 User not authorized`). Add the user to `WOODPECKER_ADMIN` on the
Woodpecker server, then log out and back in: the admin flag is written to
the user record at login, a server restart alone is not enough.

## File layout

Every release has its own folder in `file_container_path`, `<name>/<version>/`:

```
mygame/1.2.0/mygame-1.2.0.metadata.json
mygame/1.2.0/mygame-1.2.0.html.zip
mygame/1.2.0/mygame-1.2.0-win-x64.zip
mygame/1.2.0/html/index.html          # the html zip, unpacked
mygame/1.2.0/docs/                    # the docs zip, unpacked
_runtimes/emulatorjs-4.2.3/           # the installed runtimes
directories/C64/                          # the feeds' folders
```

The uploads keep their names, so a download is still called
`mygame-1.2.0-win-x64.zip`; a kind the engine unpacks becomes a folder named after
the kind. `POST /build/upload` writes into the folder and refuses a software name
that is one of the root folders the engine keeps for itself (`_runtimes` and the
first folder of every feed path, `WarpEngine::Catalog::ReleaseLayout.reserved`).

Before 3.4 the container was flat (`mygame-1.2.0.prg`, `mygame-1.2.0/` for the
html build, `mygame-1.2.0-docs/`). `bin/rails warp_engine:files:restructure`
(`DRY_RUN=1` only lists) moves such entries into their release's folder and points
the asset and download records at the new paths; an entry no release owns stays
where it is and is listed. The old URLs keep working: `GET /file/<old path>`
answers 301 with the new place, and `GET /api/download?path=<old path>` serves the
file from it.

## Storage

Build artifacts are served through a storage adapter. The default is the
local filesystem under `file_container_path` — byte for byte the behaviour
the engine always had:

```ruby
storage :local   # default
```

A host that keeps its artifacts elsewhere (an object store behind a CDN, for
example) can plug in its own object instead of patching the engine. The
contract is three methods:

```ruby
class MyObjectStore
  def file?(relative_path)      = ...   # true/false
  def directory?(relative_path) = ...   # true/false

  # Return a WarpEngine::Storage::Location:
  #   Location.file(absolute_path)  — the engine will send_file it
  #   Location.redirect(url)        — the engine will redirect (signed URL)
  def locate(relative_path, filename: nil, expires_in: nil) = ...
end

storage MyObjectStore.new
```

`GET /api/download` and `GET /file/*` both go through the adapter, so a
signing adapter turns them into redirects without any further change.
`WarpEngine::Catalog::DownloadService#create` still returns an absolute path (and
`nil` when there is none), so existing callers keep working;
`#locate` is the new entry point that can also hand back a redirect.

**Serving only.** Ingestion — `POST /build/upload`, archive extraction and
the admin file manager — still writes to the local disk. A remote adapter
needs its own upload path today.

## Runtimes

A runtime is what a release plays in on the web: EmulatorJS, the TIC-80 player, a
host's own. The engine keeps each version of it **once**, under
`_runtimes/<name>-<version>/` of the file container, and renders the player page
of a release from the runtime's template and the release's own asset (usually the
package) at `GET /play/<name>/<version>`. The release needs no `html` build of
its own; a fix in the runtime reaches every release, and a browser caches the
runtime's files once for all of them (they are served `immutable` for a year).

A runtime knows nothing of platforms. **A platform binds to a runtime**, with the
parameters it needs, and the binding is many-to-many: EmulatorJS serves the C64
and the Plus/4 (and any platform with a libretro core), and a platform may offer
more than one runtime, one of them the default.

| Builtin runtime | Files come from | Bound by |
|---|---|---|
| `emulatorjs` | downloaded from `cdn.emulatorjs.org`, SHA-256 checked per file (`app/modules/platform/lib/runtime/checksums/`), cores as components | `c64` (`vice_x64sc`), `plus4` (`vice_xplus4`), `dos` (`dosbox_pure`, isolated) |
| `tic80` | uploaded by a build (`POST /build/runtime`): the player of a TIC-80 Pro build | `tic80` |

### Installing

```sh
bin/rails warp_engine:runtimes:install            # every downloaded runtime, the cores the platforms need
bin/rails warp_engine:runtimes:install NAME=emulatorjs COMPONENTS=core:vice_x64 DRY_RUN=1
bin/rails warp_engine:runtimes:list               # versions, components, size, releases bound
bin/rails warp_engine:runtimes:verify             # every file against its SHA-256
```

Run `install` after every deploy (it only fetches what is missing; installed files
never change). An uploaded runtime arrives from its build:

```sh
curl -fsS -H "X-Update-Secret: $TOKEN" -F name=tic80 -F version=1.1.2837 \
     -F file=@tic80-runtime.zip https://games.example.org/build/runtime
```

The zip's declared files are taken (others ignored); the same version again with
the same files answers 200, with other files 409.

### Choosing and binding

```ruby
WarpEngine.configure do
  runtime :emulatorjs, version: "4.2.3"          # the version new releases bind to (default: the newest)

  platform_web :c64, :emulatorjs, as: :fast, core: "vice_x64"   # a second binding
  platform_web :c64, :fast, default: true                       # make it the default
  platform_web :plus4, :emulatorjs, enabled: false               # switch one off

  register_platform "amiga" do
    kind :package, ext: ".adf", required: true
    libretro "puae", name: "PUAE"                                # the platform's libretro core
    web :emulatorjs, core: :libretro                             # bind a platform of your own
  end

  register_runtime "ruffle" do                                   # a runtime of your own
    label "Ruffle"
    source :upload
    files "ruffle.js", "*.wasm"
    template Rails.root.join("runtimes/ruffle.html")
  end
end
```

A platform's libretro core is declared once, with `libretro` (the builtin ones:
`c64` `vice_x64sc`, `plus4` and `c16` `vice_xplus4`, `dos` `dosbox_pure`, `tic80` `tic80`).
A web binding takes it with `core: :libretro`, the RetroArch store engine's config
boots the platform's playlist with `<core>_libretro`, and `GET
/build/platforms/:name` lists it under `libretro`: the browser and RetroArch run a
release on the same core.

A DOS program plays from its package zip as it is: the page appends a
`start.conf` to the zip in the browser (DOSBox Pure takes a `.conf`), copies the
program folder to `C:\APPS\` (where WEDOS installs it; the binding's
`dos_root`) and starts `web.start` from `we.metadata.json`, or else the folder's
`.BAT`, `.COM` or `.EXE`, in that order.

A binding may say `isolated: true` when its runtime needs `SharedArrayBuffer` (a
threaded core): the page is then served with `Cross-Origin-Opener-Policy` and
`Cross-Origin-Embedder-Policy`. A template is plain HTML with `{{ title }}`
(escaped) and `{{ json params.core }}` (JSON for a script) placeholders; it sees
`title`, `name`, `version`, `payload_url`, `runtime_url`, `isolated`, `params`,
`start` and `category` (the software's).

The C64, the Plus/4 and the C16 play their joystick (port 2) from the keyboard too: the
EmulatorJS binding's `joystick` parameter names the keys (`KeyboardEvent.code`
values), the arrows and Space by default, and the page hands those to the
joystick instead of the machine. F9 (`toggle`) switches between the joystick and
the machine's keyboard; a software of the `categories` (`game`) starts on the
joystick, the rest (a tool, a store) on the keyboard. A gamepad stays the
joystick, and on a phone or tablet the page shows a D-pad and a Fire button.

The EmulatorJS binding's `options` are the core options the core starts with; its
`later_options` are set in the running core: `frame` is how many frames the core has
drawn by then, `steps` a list of option hashes, set one after the other.

```ruby
platform_web :c64, :emulatorjs, as: :wasd, core: "vice_x64sc", options: { "keyboardInput" => "enabled" },
             joystick: { "up" => "KeyW", "down" => "KeyS", "left" => "KeyA", "right" => "KeyD",
                         "fire" => "ShiftRight", "toggle" => "F9", "categories" => %w[game] }
```

### Publishing and playing

A publish binds the release to the platform's default binding in the runtime
version the host chose, when that version is installed with the components the
binding names; otherwise the release stays unbound and plays (if at all) from its
`html` asset. `we.metadata.json` may steer it:

```json
{ "web": { "runtime": "fast", "params": { "options": { "keyboardInput": "enabled" } }, "enabled": true } }
```

`enabled: false` keeps a release off the web, its `html` folder too. The catalog API gives every release
`playUrl` (its runtime page, else its `html` folder) and `players` (every binding
it can play in now, with its URL: `/play/<name>/<version>/<binding>`, and its `controls`).

### Controls help

Every player in `players` carries `controls`: what the keys do in that runtime, for a
catalog to show beside the Play button. It is a list of rows, each with `keys`
(`KeyboardEvent.code` values, or `Gamepad`; any of them does the action, empty for a
row that only says something) and an English `action`:

```json
"controls": [ { "keys": ["ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight"], "action": "Joystick" },
              { "keys": ["Space"], "action": "Fire" },
              { "keys": ["F9"], "action": "Switch between the joystick and the machine's keyboard" } ]
```

A key is a position, not a letter: `KeyZ` is the key labelled Y on a German or Hungarian
keyboard, so a client shows the label of the viewer's layout where it can.

The rows come from two places. A runtime generates some from the parameters the
release plays with (`controls { |params| ... }` in the runtime DSL): EmulatorJS
describes its `joystick` parameter, so a release that turns the joystick off has no
joystick rows. A binding adds its own after them (`controls:`): the C64, the Plus/4 and the C16
say that a gamepad is the joystick and the other keys are the machine's, DOS that the
keyboard is the program's, TIC-80 lists its gamepad keys. A host changes a binding's rows
like any other binding attribute:

```ruby
platform_web :dos, :emulatorjs, controls: [ { "keys" => [], "action" => "Mouse: click into the screen" } ]
```

A row with an unknown key or no action makes the binding invalid
(`rake warp_engine:platforms:check`). `GET /build/platforms/:name` lists a binding's
own rows under `web[].controls`.

### Moving releases

```sh
bin/rails warp_engine:runtimes:migrate DRY_RUN=1       # bind releases that play from an html folder holding the runtime bit for bit
bin/rails warp_engine:runtimes:migrate UNPLAYED=1 PLATFORMS=dos EXCLUDE=we-dos,ttgwiki   # and the ones that never played on the web
bin/rails warp_engine:runtimes:prune_html DRY_RUN=1    # then drop those html folders and zips
bin/rails warp_engine:runtimes:rebind NAME=emulatorjs FROM=4.2.3 TO=4.2.4
bin/rails warp_engine:runtimes:gc DRY_RUN=1            # versions no release uses
```

`migrate` recognises the version by the files' digests, never by a guess: a
folder that holds no installed version bit for bit is skipped and reported.

SysInfo shows a *Runtimes* group (version, source, components needed and
missing, platforms, size, and the file check among the live checks), a *Plays on
the web in* line per platform, and a *Runtimes* number on the catalog strip; the
admin has a *Runtimes* page and the Admin API a `runtimes` resource.

## Feeds

A feed is a way the catalog leaves the engine or comes into it. What a feed can do comes
from its capabilities, and one type may have several:

| Type | Static | Dynamic | Pushing | Receiving | Publishing | Audience | Once per host |
|---|:-:|:-:|:-:|:-:|:-:|---|:-:|
| `wecp` | | ✓ | | | | public, per caller | ✓ |
| `directory` | ✓ | | | | | public | |
| `assembly64` | | ✓ | | | | public | |
| `rss` | | ✓ | | | | public | |
| `llms_txt` | | ✓ | | | | public | |
| `sync` | | | ✓ | ✓ | | trusted | ✓ |
| `forks` | | ✓ | ✓ | ✓ | | public | ✓ |
| `activity_pub` | | ✓ | ✓ | ✓ | | public | ✓ |
| `indie2go` | | | ✓ | | ✓ | trusted | ✓ |

- *Static* writes files when the catalog changes (`Feeds::Static#sync!`); *dynamic* answers on
  routes it draws (`Feeds::Dynamic`); *pushing* delivers catalog events to recipients
  (`Feeds::Pushing`: `#reacts_to?`, `#refusal`, `#dispatch`); *receiving* takes requests from
  outside (`Feeds::Receiving`); *publishing* puts titles up at a store and keeps track of
  them (`Feeds::Publishing`).
- A feed that exists once per host is set in the block of its `feed` line, which takes only
  `origins` besides; the others take their settings as options of the line.
- Every pushing feed writes a JSON line to the Rails log for every finished delivery, after
  `[warp_engine.TYPE]` (`event` `delivery`: `feed`, `delivery_id`, `delivery_event`,
  `recipient`, `subject`, `software_id`, `status`, `http_status`, `message`); `indie2go`
  also one per HTTP call (`event` `call`). No key is written. A log collector parses it with
  `|~ "\\[warp_engine\\.TYPE\\]" | regexp "\\[warp_engine\\.TYPE\\] (?P<payload>.*)" | line_format "{{.payload}}" | json`.
- Every `warp_engine.publish`, `warp_engine.remove` and `warp_engine.software_images`
  notification becomes a `WarpEngine::Catalog::Event` and goes to `WarpEngine::Feeds.dispatch`:
  the static feeds of the platform are refreshed, and each enabled pushing feed whose
  `origins` take the event decides in the request whether it goes out (`#refusal`) and queues
  the delivery in a job. A failing feed is logged; the others and the publish go on.
- A *public* feed is listed in `GET /api/service` (with `audience`, `capabilities` and
  `version`); the *trusted* `sync` feed only in the Admin API (`GET /api/admin/v2/feeds`).
- `sync`, `forks` and `activity_pub` exist once per host. A `feed :key, type: :sync do ... end`
  line names their key, sets `origins:` and evaluates their settings (see *Sync*, *Forks*,
  *ActivityPub*).

The format feeds take three layers on the way out:

```
feeds      wecp (/api, always on, dynamic)   directory (folders, static)   assembly64 (/leet/search, dynamic)
selection    — (per caller: SoftwareService)  WarpEngine::Catalog::Selection — which titles, which release, which file
models/seams Software, Release, ReleaseAsset · Storage, AccessPolicy, Images, DownloadService
```

Every type is a module of its own. `app/modules/feeds/TYPE.rb` holds the feed
class: it reads and checks its options, describes itself for `GET /api/service`, and
draws its routes (dynamic) or syncs (static). `app/modules/feeds/TYPE/` holds its layers:
the objects that do the work in `lib/` and take the feed — `Directory::Builder` (with
`Directory::IndexFile`, `Directory::Layouts`, `Directory::Preview`), `Assembly64::Catalog`
(with `Assembly64::Query`) — and its controllers (`Feeds::Assembly64::SearchController`),
models, services and jobs. The catalog API's controllers stay in the `catalog` module.
Names and texts written for small machines
(`WarpEngine::Names`) are shared, so a title reads the same on a directory and on Assembly64.

- **`wecp`**, the WarpEngine Catalog Protocol: the JSON API under `/api` and the files
  under `/file`, drawn by `WarpEngine::Feeds::Wecp.draw_routes`. Always on, never
  configured, and the only feed that knows a caller — sign-in, entitlements and gated
  titles live here —, so it alone has no `Catalog::Selection`. (The build and CI endpoints
  under `/build` and `/api/builds`, `/api/ci` are the way in, not a feed.)
- **`directory`**: a folder with an `INDEX.TXT` (below). *Static*: rewritten whenever
  the catalog changes.
- **`assembly64`**: the Assembly64 search API (below). *Dynamic*: answers requests.
- **`rss`**: Atom feeds of the releases and the new software for feed readers (below).
  *Dynamic*: answers requests.
- **`llms_txt`**: the catalog for AI agents as `/llms.txt` and `/llms-full.txt` (below).
  *Dynamic*: answers requests.

Every feed but `wecp` offers what an anonymous caller may have without a gate: the
kept titles of its platforms with a listed status, each with the latest release that
has the asset (`WarpEngine::Catalog::Selection`). So a directory and an Assembly64 server list
the same titles, and a change to that rule changes both.

```ruby
directory :c64, kind: "package", path: "directories/C64", extension: ".PRG"   # = feed :c64, type: :directory, platform: "c64", ...
feed :assembly64, type: :assembly64, platforms: %w[c64], hosts: %w[a64.example.org],
                    repo: "acme", repo_name: "Acme Games"
```

Every feed, directories included, is kept in `config.feeds` under its key. `GET
/api/service` lists them under `feeds` (`key`, `type`, `platforms` and what the type
adds). The configuration is checked at boot: an unknown type, option, platform or kind,
two feeds with one key, or what the feeds of a type must agree on (two directories in one
folder) stops the application.

```sh
bin/rails warp_engine:feeds:check   # every feed and what it selects (STRICT=1 fails on anything left out)
bin/rails warp_engine:feeds:sync    # rewrite every static feed (DRY_RUN=1 only says what would change)
```

### Atom feeds (`rss`)

An `rss` feed serves the catalog to feed readers and aggregators as Atom 1.0, newest first:

```ruby
feed :news, type: :rss, title: "Acme Games", software_url: "https://acme.example/games/%{name}"
```

| Path | Entries |
|---|---|
| `/api/feeds/KEY/releases.atom` | the releases; `?channel=stable` or `?channel=beta` narrows to one channel |
| `/api/feeds/KEY/software.atom` | the new software |
| `/api/feeds/KEY/software/NAME.atom` | the releases of one software |
| `/api/feeds/KEY/platform/PLATFORM.atom` | the releases of one platform |

Options: `title` (the feed titles' prefix), `software_url` (the public page of a software,
`%{name}` for its name; default `site_url`), `platforms` (empty for all), `channels` (default
`stable` and `beta`; `dev` never goes out), `allowed_tags` / `denied_tags` (in place of the
`public` audience, see *Audiences*), `limit` (default 50, at most 500) and
`hosts`. Only what the public rule lets out is listed (`Catalog::PublicRule`).

Every entry carries the catalog fields in the `we:` namespace
(`https://teletypegames.org/ns/warp-engine`), so a reader gets them without parsing the title:

```xml
<entry>
  <title>Thread of Ariadne 1.2.0</title>
  <link rel="alternate" type="text/html" href="https://acme.example/games/ariadne"/>
  <we:kind>release</we:kind>          <!-- release or software -->
  <we:software>ariadne</we:software>
  <we:version>1.2.0</we:version>
  <we:channel>stable</we:channel>
  <we:platform>c64</we:platform>
</entry>
```

`GET /api/service` lists the feed with its `feeds` paths. The SubspaceRelay gem reads these
fields into its items.

### For AI agents (`llms_txt`)

An `llms_txt` feed answers `/llms.txt` and `/llms-full.txt` at the root of the engine's mount
in the [llms.txt](https://llmstxt.org) format: Markdown an agent reads instead of the pages.
Nothing in it calls a model.

```ruby
feed :llms, type: :llms_txt, title: "Acme Games", summary: "Retro games, free and open source.",
            software_url: "https://acme.example/games/%{name}",
            sections: [ { title: "Games", links: [ { title: "Catalog", url: "https://acme.example/games",
                                                      description: "every game with screenshots" } ] } ]
```

| Path | What it holds |
|---|---|
| `/llms.txt` | the title, the summary, the host's `sections`, then the engine's own ways in: the catalog API (`/api/service`, `/api/software` and its facets, vocabulary, highlighted, download), the store registry, every public feed (directory URLs, Atom feeds, Assembly64, the fediverse, forks), the Admin API (OpenAPI, MCP, docs) when it is on, and `/build/platforms`, `/api/builds` |
| `/llms-full.txt` | the same, then every title the public rule lets out, by name: its page, platform, author, licence, newest stable or beta release and description |

Options: `title` (default `store_name`, else the host name of `site_url`), `summary`, `details`
(paragraphs under the summary), `sections` (the host's link sections, before the engine's:
`{ title:, links: [{ title:, url:, description: }] }`), `software_url` (`%{name}` for the name;
default `site_url`), `platforms` (of the titles in the full document; empty for all),
`allowed_tags` / `denied_tags` (in place of the `public` audience) and `hosts`. Of several
`llms_txt` feeds the first that answers the request's host answers. Both documents are
`text/markdown`, cacheable for five minutes; `GET /api/service` lists the feed with its
`documents` paths. A host whose web server serves its own pages in front of the engine routes
the two paths to it, as it does `/api`.

The Admin API (and its MCP tools) has the same view: `GET /feeds` lists the feeds
(the descriptor, `description`, `static`, `dynamic`), `GET /feeds/:key/check`
what one offers (`items`) and leaves out (`skipped`, with the reason); both answer 409
while the configuration is invalid.

**A type of your own** subclasses `WarpEngine::Feeds::Base`, names itself with
`type_name`, includes `WarpEngine::Feeds::Static` (and defines `sync!`) or
`WarpEngine::Feeds::Dynamic` (and defines `self.draw_routes(mapper)`), and is
registered by name:

```ruby
register_feed_type :acme, "Acme::CustomFeed"
feed :acme_tic80, type: :acme, platforms: %w[tic80]
```

A static feed is synced after every change that can alter its selection (publish,
software, release, asset or status saved or soft-deleted), for the feeds carrying the
platform, by a `WarpEngine::Feeds::RefreshJob` in the host's ActiveJob queue; one that
fails is logged and does not fail the save.

## Assembly64

An `assembly64` feed answers the Assembly64 search API under `/leet/search`, as
`hackerswithstyle.se` does, so the Assembly64 browser of an Ultimate (C64 Ultimate,
Ultimate 64, 1541 Ultimate) lists the catalog's titles and runs them from the menu.

```ruby
feed :assembly64, type: :assembly64,
       platforms: %w[c64], kinds: %w[package],
       hosts: %w[a64.example.org],
       repo: "acme", repo_name: "Acme Games",
       categories: { utility: "tools" }
```

A title shows its cleaned title and author as name and group, the Assembly64 category of
its catalog category and the year of its release. Its own metadata on the feed (the
*Feed metadata* tab of the software's admin page, or the Admin API) overrides any of the
four: `name`, `group`, `category` (an Assembly64 category) and `year`.

| Option | |
|---|---|
| `platforms` | the platforms in the selection (default `["c64"]`) |
| `kinds` | the asset kinds in the selection (default `["package"]`); the file's extension is its `type` |
| `allowed_tags`, `denied_tags` | optional `tag:value` lists in place of the `public` audience (see *Audiences*) |
| `hosts` | the host names it answers (`host` for one); empty for any |
| `repo`, `repo_name` | the entry of the `repo` preset (default the feed key, `WarpEngine`) |
| `categories` | catalog category → Assembly64 category; unnamed ones are tried as is, then with an `s`, then `default_category` |
| `default_category` | default `games` |
| `client_ids` | the `Client-Id` values accepted; empty (default) for any |
| `max_results` | the most results a search returns (default 100) |
| `name_length` | the longest file name, extension included (default 16) |

| Endpoint | Answers |
|---|---|
| `GET /leet/search/aql/presets` | the search form: `repo`, `category`, `type`, `date` (from what is in the selection), `latest`, `sort`, `order` |
| `GET /leet/search/aql?query=` | a search, at most `max_results` results and under 16 000 bytes of JSON (the stock firmware drops a larger one) |
| `GET /leet/search/aql/START/COUNT?query=` | a page of a search |
| `GET /leet/search/entries/ID/CATEGORY` | `contentEntry`: the title's files (`path`, `id`, `size`, `date`) |
| `GET /leet/search/bin/ID/CATEGORY/FILE` | the file, `application/octet-stream`, through the download service (access check, download log) |

A download through the feed is logged with the feed's key (`feed`) and the
caller's `Client-Id` (`client_id`), so the statistics tell the Ultimate's downloads
from the catalog API's: the admin's *Download Stats* shows and filters both, the Admin
API's `GET /downloads` takes `feed` (exact; `none` for the catalog API) and
`clientId`.

A result is `id` (the software id, a string), `name` (title), `group` (author), `year`,
`category` (the Assembly64 id of the category) `updated` and `type`. The query is
Assembly64's AQL, `(name:"ra") & (category:games) & (date:2026)`: `name`, `group`,
`repo`, `category`/`subcat`, `type`, `date`/`year` and `latest` narrow it, `sort`
(`name`, `group`, `year`) and `order` order it, and a condition on anything else
(`handle`, `event`, `rating`) matches nothing. A file is named as on a directory: the
`directory_name` or `name`, in capitals, plus the extension (`ARIADNE.PRG`).

**Reaching it.** The stock firmware asks `hackerswithstyle.se` (or Commodore's
CommoServe) and nothing else, over plain HTTP on port 80. A machine with a configurable
server list — the Spiffy patch's `/flash/config/server.json` — needs one entry:

```json
{ "assembly64": [ { "name": "Assembly64" }, { "name": "Acme Games", "host": "a64.example.org" } ] }
```

so serve the feed's host over plain HTTP on port 80, without a redirect to HTTPS, and
mount the engine at `/` (the paths are fixed by the clients).

## Directories

A directory is a folder the engine keeps in step with the catalog: for one platform, the
latest build of every public title, under a fixed name with no version in it, and an
`INDEX.TXT` that lists them. It is for clients that cannot read the JSON API — a C64
store that fetches the index and the files over plain HTTP, a DOS installer that reads
folders over FTP — and it is off unless the host asks for one:

```ruby
directory :c64, kind: "package", path: "directories/C64", extension: ".PRG", name_length: 16, preview: "c64",
            urls: [ "ftp://ftp.example.org/C64", "http://archive.example.org/C64" ]
directory :dos, key: :apps, kind: %w[package win_x86], layout: "folders", path: "directories/APPS",
            urls: [ "ftp://ftp.example.org/APPS" ]
```

A directory is a feed of the type `directory` (`WarpEngine::Feeds::Directory`), keyed by its
platform unless `key:` names another.

| Key | |
|---|---|
| `platform` | whose titles go on the directory |
| `kind` | which asset of the release (`ReleaseAsset` kind), or a list of them |
| `layout` | `flat` (default): one file a title; `folders`: one folder a title (below) |
| `path` | the folder, relative to `file_container_path` |
| `extension` | `flat` only: the extension on the directory, in capitals; a title whose file has another one (a `.d64` on a `.PRG` directory) is left out, or held by another directory of the platform with that extension (`directory :c64, key: :c64_disks, path: "directories/C64DISK", extension: ".D64"`) |
| `name_length` | the longest file name, extension included (default 16); for `folders`, the longest folder name (default 8, as DOS has it) |
| `allowed_tags`, `denied_tags` | optional `tag:value` lists in place of the `public` audience (see *Audiences*) |
| `urls` | optional: where the host serves the folder (`ftp`, `http`, `https`) |
| `preview` | optional, `flat` only: a picture of each title beside its file (`c64`, below) |

The configuration is checked at boot: an unknown platform, kind or layout, a path outside
the container, two directories in one folder, a URL without one of those schemes, or a storage
adapter other than `:local` stops the application rather than leaving a directory empty.

**Serving it is the host's.** The engine writes the folder; it runs no FTP or HTTP server
of its own. A host points its servers at the folder and names their addresses in `urls`,
which `GET /api/service` lists with the directory's feed under `feeds` — so a page or a
client can say where a directory is. A machine that cannot speak HTTPS cannot ask the API, so a client for one keeps
its own default address and lets its user change it.

**What goes on a directory.** Every kept software of the platform whose status is listed and
which the access policy shows an anonymous caller without a gate; of each, the latest
release (`WarpEngine::Catalog::ReleaseChannel.latest`) that has the asset. The file is named after the
software's `directory_name`, or, without one, its `name` — in capitals, with anything but
`A–Z`, `0–9` and `-` turned into a dash, cut to fit `name_length`. Two titles that would
share a name: the older one keeps it, the other is left off and reported.

```
directories/C64/
  INDEX.TXT
  ARIADNE.PRG
  BLESSINGOFRA.PRG
```

**`INDEX.TXT`** is ASCII, one title a line, sorted by title, after a header naming the
format and the fields:

```
#SHELF 3 file|version|size|crc32|title|author|description|category|preview|tags
ARIADNE.PRG|1.1.0|10561|3c0f5d2a|Thread of Ariadne|Teletype Games|Co-op labyrinth for two.||ARIADNE.PVW|ORIG AI/H
WE64.PRG|1.0.0|31816|5e1d0c3b|WE64|Teletype Games|The store on the C64.|tool|WE64.PVW|
```

`crc32` is zlib's, in hexadecimal. `category` is the software's category key (empty for
none), `preview` the name of its picture on the directory (empty for none), `tags` the
abbreviations of its named tags separated by spaces (see *Named tags*; empty for none). Text is
transliterated to ASCII, `|` and line breaks become spaces, and a line is at most 255
bytes — the description is what gets cut. Version 1 of the format (1.2–1.9) ended after
the description; the two fields came after it so that a version 1 reader still reads a
version 2 line right; version 3 (11.6) added `tags` at the end the same way.

**Previews.** A flat directory with `preview: "c64"` also holds `NAME.PVW` beside `NAME.PRG`
for every title with an image in its gallery (the default one, else the first): a C64
bitmap a client can put on the screen as it comes (`WarpEngine::Feeds::Directory::Preview::C64`),
9003 bytes in hires, 10003 in multicolor:

| Bytes | |
|---|---|
| 1 | mode: 0 hires, 1 multicolor |
| 1 | background color (multicolor) |
| 1 | border color |
| 1000 | screen matrix |
| 1000 | color RAM, multicolor only |
| 8000 | bitmap, 8 bytes a cell, cells row by row |

The image is read as a 384x272 VICE frame when its border band is of one color, as a
320x200 screen when its shape is near that, and is fitted into the screen otherwise. Every
pixel takes the nearest of the 16 colors, and the picture is drawn both ways — two colors
in each 8x8 cell, or a shared background and three colors in each 4x8 cell — and the one
closer to the image is kept. A preview is rendered again when it is missing, its title
gets a new release, or its image file is newer; an image that cannot be read leaves the
title without one (and is logged).

**A `folders` directory** holds a folder for each title and kind, the layout WEDOS reads:
the asset is a zip with the folder at its top, and the platform's service names the folder
from the release's uploaded metadata (`directory_folder(metadata, kind)`; on `dos` the `dos`
block: `folder` for the `package`, `win32_folder` for `win_x86`). The engine unpacks the
folder without its `settings` files, so an update never overwrites an installed program's
configuration, and writes two files into it:

```
directories/APPS/
  INDEX.TXT
  WEDOS/  WEDOS.EXE  README.md  LICENSE  INFO.INI  FILES.LST
  WEDOSW/ WEDOSW.EXE README.md  LICENSE  INFO.INI  FILES.LST
```

- `INFO.INI`: `[program]` with `name`, `description`, `version` and `platform` (`DOS` or
  `WIN32`), then `genre` (the label of the software's category) and `year` (the year the
  release was made) when they are known, CRLF line ends; WEDOS turns `name`, `genre`,
  `year` and `description` into a `METADATA.INI` for GMENU;
- `FILES.LST`: `crc32 size path` for every file but itself, sorted, CRLF line ends, which
  the client checks its downloads against.

A title without the metadata, or with a folder name that does not fit, is left off and
reported. `INDEX.TXT` lists the folders as a flat directory lists files (its name has a dot,
so WEDOS does not take it for a program). A folder is built next to the old one and
swapped in. Only folders the index listed are ever removed, so a folder put there by hand
stays.

**When it changes.** A directory is rebuilt whole, from the database, whenever something
that decides its content changes: a publish (`warp_engine.publish`), and any committed
change or soft delete of a software, a release, a release asset or a status. A rebuild
that changes nothing writes nothing; a file is copied again only when its version, size
or source is newer. The new files land under a temporary name and are renamed into
place, `INDEX.TXT` is replaced last, and only then are the files that left the directory
removed — so a reader never finds a line whose file is missing. A rebuild that fails is
logged and does not fail the save that caused it. A flat directory's folder belongs to the engine;
nothing else should write into it.

A change the engine cannot see — an access policy that starts gating a title for
reasons of its own — needs a rebuild by hand:

```sh
bin/rails warp_engine:feeds:check            # what each directory holds, what another directory of the platform holds (other) and what it leaves out (STRICT=1 fails on the last)
bin/rails warp_engine:feeds:sync             # rebuild every directory (every static feed)
DRY_RUN=1 bin/rails warp_engine:feeds:sync   # only say what would change
```

## Images

An image is not a catalog concept: the same picture library serves covers,
screenshots, avatars and whatever else a site has. So the engine owns only the
link — `SoftwareImage`, ordered, with one default — while the `Image` model, the
uploaded files and the admin page live in the host. `rails g warp_engine:install`
writes a working one (`app/models/image.rb`, `app/controllers/api/images_controller.rb`,
a `create_images` migration); the engine talks to it through an adapter:

```ruby
image_class "Image"   # default
```

The default adapter expects that model to answer `original_filename`,
`content_type`, `file_path` and `file_upload=` (the generated one does), and
publishes every image as `/api/image/<id>` — the address clients have always
used, which is why the generated route serves exactly that. A host that keeps
its pictures somewhere else replaces the adapter instead:

```ruby
class MyImageLibrary
  def model_name                = "Media::Picture"
  def model                     = Media::Picture
  def url_for(image_id)         = "https://cdn.example.com/#{image_id}.webp"
  def build_from_upload(upload) = Media::Picture.new(file_upload: upload)
  def label_for(record)         = record.title
  def available?(record)        = record.stored?
  def select_options            = Media::Picture.order(:title).pluck(:title, :id)
end

image_adapter MyImageLibrary.new
```

`url_for` is what lands in the catalog JSON (`imageUrl`, `images[].url`) and in
the admin previews; `select_options` fills the image picker on the software
form; `build_from_upload` is what "upload a new image" on that form calls.

The Admin API's `images` resource (and so its MCP tools) manages the library
itself: `GET /images` (`q` filters on the name), `GET /images/ID`, `POST /images`
(multipart `file`, optional `name`), `PATCH /images/ID` (`name`: renames it, the
file keeps its own name) and `DELETE /images/ID` (409 while the host model
refuses, such as an image still in use). It needs three more adapter methods,
the `_Library` interface, which `HostModel` has; an adapter without them has no
`images` resource:

```ruby
def library(search = nil) = Media::Picture.order(:title).then { |s| search ? s.where("title LIKE ?", "%#{search}%") : s }
def rename(record, name)  = record.tap { _1.title = name }
def delete(record)        = record.destroy.present?
```

**The `images` table stays where it is.** Moving the model out of the engine did
not touch it: the engine no longer creates it (the install generator does, as
host code), and `software_images.image_id` still points at the same rows.

## Store engines

`batocera` and `retroarch` are platforms whose releases are store engines: the
program that puts this catalog's games on a Batocera box or into RetroArch's
library (`we-batocera`, `we-retroarch`). A release is one `.tar.gz` (the
`package` kind) holding the engine, the shared core and the engine's own
`install.sh`; the `store_engine` pipeline checks and packs it with its own commands
and releases on tags. The engine is the one Python file at the repository's root: the
check compiles it, wants its `VERSION` to match `we.metadata.json` and `CORE_VERSION` to
be a we-core tag, and runs shellcheck on `install.sh` and `uninstall.sh`; the package
step writes `dist/release.tar.gz` with the engine, `install.sh`, `uninstall.sh`,
`config.example.json`, `README.md`, `LICENSE` and the `warpstore.py` of the pinned
we-core. Its `docs` step (the kind is optional) runs a pinned
[pdoc](https://pdoc.dev) over the Python modules the archive packs, the engine
and the core it pins, and uploads `<name>-<version>-docs.zip`.

The catalog serves each of them, publicly, under `/api/stores/<client>/`:

| Path | What |
|---|---|
| `install.sh` | the installer: downloads the release the machines run and runs its `install.sh` with the store config below |
| `config.json` | the store config: this catalog, the store's name and id, the folder, what it lists (`catalog.audience` `clients`, the store's own `catalog.allow` / `catalog.deny`, and `catalog.statuses` for engines before WECP api 12 while the catalog has a status), the logo, the platforms the engine has, and `store.api.release` |
| `release` | `{ software, version, url, size }`: the release the machines run |

An installed engine reads `release` at the start of every sync; when the
version differs from its own it downloads the archive, checks its size, moves
the new engine and core over the installed ones and carries on in the new
engine. The release is the newest stable one with its archive, unless the host
pins a version — a rollback for every machine at once.

What the host sets per store engine is a `WarpEngine::Clients::Config` (the *Store
Engines* admin page, or the Admin API's `client_configs`, which the MCP server
offers too): the catalog software it is released as (default
`we-batocera` / `we-retroarch`), the store's name (default `store_name`, else the
host), its id and subfolder (default from the host name), the logo (http(s) URLs ending in
`.png` or `.svg`) and the pinned version. A blank field takes the default. What a store engine
lists is the initializer's: `client_rule :batocera, allow: %w[status:released status:archived]`
(`tag:value` lists in place of the `clients` audience; without it the audience decides).

## Store registry

`GET /api/stores` is the registry the [WarpEngine Desktop](https://wiki.teletypegames.org/stores/we-desktop)
reads on its first run: which catalogs it can install. A record is a name and a catalog
address and nothing else — how a store behaves is fixed in each installed client:

```json
[ { "name": "My Studio", "catalogUrl": "https://games.mystudio.example" } ]
```

By default the list is this catalog alone, under `store_name` or, without it, the host
name of its address. So a client built for your catalog (`make dist STORES_API=https://games.mystudio.example/api/stores`,
or a branded build, which reads its catalog's registry on its own) offers your store and
nobody else's. `GET /api/service` names the registry's address under `stores`, and the
SysInfo page shows which registry is in use.

```ruby
store_name "My Studio"

# a fixed list; :own stands for this catalog
store_registry [ :own, { name: "Friends' Games", catalog_url: "https://friends.example" } ]

# the host's own records: an object answering stores(catalog_url:) with
# WarpEngine::Clients::StoreRegistry::Entry objects or name/catalog_url Hashes
store_registry StoreDirectory.new

# no registry: GET /api/stores answers 404, /api/service reports stores: null
store_registry :none
```

Records without a name or an http(s) catalog address are left out. The endpoint is
public: a client has nobody to sign in as before it has a store.

## Access

Who may see a title, and who may download it. The default answers "everyone" to
both — every software listed, every artifact served, no prices — which is the
catalog the engine always had:

```ruby
access_policy :open   # default
```

A host that sells supplies a policy instead. The contract is three methods:

```ruby
class MyStore::AccessPolicy
  # Which titles GET /api/software lists at all.
  def visible_software_scope(subject: nil) = ...   # an ActiveRecord scope

  # What a client is told about one title.
  def access_for(software:, subject: nil)
    WarpEngine::Access.new(
      gated: true, entitled: false,           # needs an entitlement; this caller has none
      price_cents: 1490, currency: "EUR",
      purchase_url: "https://shop.example/games/slug",
      web_url: "https://shop.example/play/slug"   # nil keeps the engine's own /file/ path
    )
  end

  # nil refuses the download; a Grant allows it.
  def authorize_download(asset:, subject:, request:) = WarpEngine::Access::Grant.new
end

access_policy MyStore::AccessPolicy.new
```

`subject` is whoever the request authenticated as, or `nil` for an anonymous
caller — deliberately untyped, because the engine has no user model and whose
object this is belongs to the host.

Every catalog entry carries an `access` block, **including under the open
policy**, so a client never has to tell "this catalog says nothing" from "this
title is not gated":

```json
"access": { "gated": false, "entitled": true, "price": null,
            "purchaseUrl": null, "webUrl": null }
```

The vocabulary is generic on purpose. A client reads more than one store, and a
word from any one host's domain would make it specific to that host.

**A policy that raises is treated as a refusal**: an empty catalog and a denied
download, logged. An artifact served because the gatekeeper crashed is the one
failure mode this engine must not have.

## Access control

Who may do what in the admin and over the Admin API (its MCP server included).
Without an `access_control` block whoever signs in to the admin may do everything,
and a token what its scopes say. With one, what no role allows is refused:

```ruby
access_control do
  # the host's own admin pages: a model or the name of a register_page
  resource :events,  group: :site, model: "Event"
  resource :preview, group: :site, page: "SEO preview"

  role :admin do
    can :manage, :all
  end

  role :author, label: "Author" do
    can :read, :all
    cannot :manage, group(:access)
    can :create, :softwares
    can %i[update destroy], :softwares, own: true
    can :manage, %i[releases release_assets links software_images], own: true
  end

  role :viewer do
    can :read, :all
    cannot :read, group(:access)
  end

  default_role :viewer        # whoever was given none; without it they may do nothing
end
```

- **Resources and actions.** The engine's are in `WarpEngine::Access::Permissions`, in the
  groups `catalog`, `platform`, `feeds`, `access` and `system`; the actions are `read`,
  `create`, `update`, `destroy` and a few of their own (`trigger`, `publish`, `rotate`).
  `:manage` is all of them. An unknown name is a `ConfigurationError` at boot. An action that
  hands out a secret is never `read`.
- **The order counts** within a role: a later line overrides an earlier one. With more
  roles it is enough if one allows it.
- **`own: true`** holds for the software whose `owner` is the person, and for what belongs to
  it: releases, assets, links, images, feed metadata, the CI repository. Reading is never
  narrowed. Whoever creates a software owns it; the *Owner* field of the software page and
  `ownerId` of the Admin API change it, with the right `assign_owner`. With such a role an
  asset's path must be in the folder of its release.
- **Who has which role** is in the table `role_assignments`: *Access → Roles* in the admin, or
  the rake below. The last person with a role that may do everything cannot lose it. A host
  that keeps the roles itself gives `roles_from ->(person) { %i[author] }`.
- **Tokens.** An admin token can do what its scopes *and* the roles of its owner allow, asked on
  every call. The tokens of the pipelines (`update`, `upload`) and of the sync peers belong to
  a machine: roles do not touch them, so issuing one needs the right to change any software.
  A pipeline with such a token can publish other titles too, unless
  `enforce_software_ownership` is on.
- **The admin pages.** The engine puts its ActiveAdmin adapter and a 403 page in place itself,
  unless the host set its own `authorization_adapter` or `on_unauthorized_access`. Every
  action of every page is asked for, member, collection and batch actions of the host included; one
  that is not an action of its resource counts as `update`. A page in no resource can be opened by
  nobody. In a page `authorized?(:update, record)` or `allowed_to?(:update, :events)` hides a
  button.

```sh
rake warp_engine:access:grant  SUBJECT=AdminUser:1 ROLE=admin
rake warp_engine:access:revoke SUBJECT=AdminUser:1 ROLE=admin
rake warp_engine:access:matrix   # what each role may do
rake warp_engine:access:check    # every admin page has a resource
rake warp_engine:access:owners   # the software nobody owns
```

## Client sign-in

A desktop client has no cookie jar and no browser session, so it cannot host a
login form without asking somebody to type a password into a window that is not
a browser. The engine implements the device authorization grant (RFC 8628)
instead — but only where a host has said whose tokens these are:

```ruby
access_token_owner_class  "User"      # nil (default): no sign-in at all
identity_verification_url "/devices"  # your page where a person types the code
device_code_ttl           600
device_code_interval      5
```

With `access_token_owner_class` unset, `/api/auth/*` answers 404 and
`GET /api/service` reports `auth: null`, so a client offers no sign-in.

The flow:

1. the client `POST`s `/api/auth/device` and shows the `userCode` it gets back;
2. the person opens `verificationUrl` in a browser and types that code;
3. **your page** calls `WarpEngine::Access::DeviceGrantService#approve(user_code:, subject:)`
   with the signed-in user — approving needs a session and HTML, neither of
   which is the engine's business;
4. the client's next `POST /api/auth/device/token` carries the token away. It is
   handed over exactly once and never stored in the clear afterwards.

### Tool sign-in

An editor extension or a script needs an Admin API token, not a catalog one, and it
needs no person identity from the host: it asks for Admin API scopes, and an
administrator approves it in the admin.

1. the tool `POST`s `/api/auth/device` with `scopes[]` (`admin:read`, `admin:write`,
   `admin:tokens`) and shows the `userCode`;
2. an administrator opens `verificationUrlComplete` — by default the admin's
   *Tool Sign In* page (`/admin/tool_sign_in?code=…`; `tool_verification_url` moves it),
   sees the tool's name and the scopes, and approves or denies;
3. the tool polls `POST /api/auth/device/token` as above and gets a token with the
   scopes it asked for, owned by the approving administrator.

A tool sign-in works wherever the Admin API is enabled; it needs no
`access_token_owner_class`. A scope outside the Admin API ones answers 422.

### Recognising a browser

A bearer token is what a *client* carries; a browser carries a session, and the
engine has no idea what a session is. A host that wants its signed-in visitors
recognised on these endpoints too — so that clicking a download link on the site
works the same way the client's download does — says how:

```ruby
subject_resolver { |request| request.env["warden"]&.user }
```

Without one, a request with no bearer token is anonymous, which is what the
read-only API always did. A resolver that raises is logged and treated as
anonymous rather than taking the request down with it.

The token is a `WarpEngine::Access::ApplicationToken` with the `catalog` scope, sent as
`Authorization: Bearer …`. `DELETE /api/auth/token` revokes it (signing out),
and the admin lists both kinds of token and the sign-ins behind them.

## Publish events

Publishing a release emits an `ActiveSupport::Notifications` event, so a host
can react to a new build without hanging a callback on the models:

```ruby
ActiveSupport::Notifications.subscribe("warp_engine.publish") do |*, payload|
  payload[:software]  # WarpEngine::Catalog::Software
  payload[:release]   # WarpEngine::Catalog::Release
  payload[:platform]  # "godot"
  payload[:name]      # "mygame"
  payload[:version]   # "1.2.0"
  payload[:source]    # :ci, or :sync when another engine pushed it (4.5)
end
```

Hosts that must support older engine versions can feature-detect with
`WarpEngine.respond_to?(:instruments_publish?) && WarpEngine.instruments_publish?`.

Downloads emit one too — `warp_engine.download`, with `path`, `asset`,
`release`, `software`, `subject` and the `Download` record — so a host can keep
its own account of who fetched what without reaching into `DownloadService`.

## Stores elsewhere

A store somewhere else may carry our titles too. Store links and feed metadata know no
particular store; the one store the engine sends titles to is Indie 2 Go (the `indie2go`
feed).

**Store links.** List the base URLs of the stores in the initializer:

```ruby
external_stores "https://itch.io", "https://csdb.dk" => "CSDb", "https://plus4world.com" => "Plus4World"
```

A software link whose URL is under one of them is the software's page in that store; there is
nothing to mark on the link. A link needs only its URL: a label left empty becomes the name of
the store, its host name when the list gives no name, and the host name of the URL for a link to
no store. A page on a subdomain counts too
(`https://studio.itch.io/game` is on `https://itch.io`), `http`/`https` and `www.` make no
difference, and a base URL with a path takes only the pages within it. The catalog API gives
every link its `store` (true or false) and `baseUrl`, so a frontend can show the stores apart.
The `indie2go` feed writes its own link after a successful send; list its address too. A publish
does not touch the links.

**Store updates.** A new release has to get into every store. A store link remembers the release
last carried there, not a flag: it is up to date while that is the software's latest stable
release, so a new release puts it back on the list by itself, and a beta or a dev build does
not.

*Catalog → Store Updates* in the admin lists what waits (per store, or all), with the store
page, the latest release's files and notes; a tick names the release seen on the page, so
one that came out meanwhile stays due. The software's *Links* tab shows the same on each store
link (the release in the store, the latest one) with a tick of its own. The `indie2go` feed ticks its own link with the release it
sent. The Admin API has the same: `GET /store_updates` (`?baseUrl=https://csdb.dk&all=true`),
`POST /links/ID/carried` (`{ "releaseId": 42 }`, 409 when a newer one came out) and
`DELETE /links/ID/carried`; a link gives `carriedReleaseId`, `carriedAt` and `updated`. The
public catalog does not show it.

**Feed metadata.** A feed may ask for fields the catalog does not have; its type decides
which, not the host. A field is `string`, `text`, `boolean`, `integer`, an enum, an array of
values or a nested object, `required` or `requiredIf` a boolean field beside it, with a
`default` and a `limit`. Some fields are mapped from the software (an attribute or a tag);
the rest is the feed's own metadata, kept per software and feed; it is edited on the *Feed
metadata* tab of the software's admin page, set by
`PUT /api/admin/v2/feeds/KEY/softwares/NAME/metadata`, or sent with a publish
(`"feeds": { "indie2go": { "genre": "puzzle" } }`). Saved values win over mapped ones, mapped
ones over defaults. `GET` on the same path gives the schema with the mapped fields. The types
with a schema:

- `assembly64`: `name`, `group`, `category`, `year`.
- `activity_pub`: `hashtags` (extra words for the software's posts) and `summary` (its
  `%{summary}` instead of the release notes or the description).
- `indie2go`: the fields Indie 2 Go's `/warp-engine/metadata` takes — `title` (mapped
  from the title), `short_hu`, `short_en` (mapped from the description), `genre`, `genai`
  (mapped from the host's `content` tag when it has one: `ai_generated` and `ai_assisted`
  are `true`) and `genai_note`, `cloud_save`, `release_mode`, `demo` (mapped from the
  `status` tag), `platforms`, `mobile`, `orientation`, `controls` and the `content` ratings
  (`violence`, `blood`, `sex`, `language`, `fear`, `drugs`, `gambling`, `hate`, `extremism`,
  `purchases`, `limited`, `lootbox`, `crypto`, `daily`, `chat`, `location`, `data`, `links`,
  `ai_runtime`; each defaults to its mildest value).

**The `indie2go` feed.** Sends titles to [Indie 2 Go](https://indie2go.com). It exists once per
host, pushing, publishing and trusted; its settings go in the block of its `feed` line. A title goes under one `transaction_id`: `POST /warp-engine/metadata` (the composed
metadata, the catalog URL, `platforms` and the release with its version, changelog from the
release notes and the size and SHA-256 of every target's ZIP), `POST /warp-engine/image` (the
cover, then up to 8 screenshots), then every ZIP to the upload address the metadata answer gave
its target. The targets are `web` (the web build, always), `win64` (the release's `win_x64`
ZIP) and `linux64` (its `linux_x64` ZIP); a desktop target without a ZIP is left out. A ZIP of
100 MB or more goes in chunks (start, chunks in order, finish), and picks up where the store
says after a `bad_offset`. A web ZIP above 300 MB or a desktop one above 2 GB fails the send
before any call. The store shows the release once every target is in and passed its virus
check; the publication keeps its state (`waiting`, `in_review`, `published`). While the store
is still checking the previous update (`update_in_review`) the send waits 10 minutes and tries
again, four attempts in all. A picture goes as PNG, JPEG or WebP: a GIF
is sent as a PNG of its first frame, another type fails the send. `picture_min_size 320, 180`
scales a smaller PNG or GIF up by the smallest whole number that fits, pixel for pixel. Every
call overwrites what the store had; the API key goes in a Bearer header.

```ruby
feed :indie2go, type: :indie2go do
  api_key          Rails.configuration.x.indie2go.api_key
  allowed_tags     %w[publish_indie2go:true]
  ready_platforms  tic80: :runtime_bundle, phaser: :html
  targets          :web, :win64, :linux64
  picture_min_size 320, 180
  publish          :manual
end
```

- Without `api_key` the feed is off. `targets` narrows what it sends (default all three;
  `web` always goes). `base_url` sets another address of the store, and
  `catalog_url` (with `%{name}`) another page of a software here.
- `ready_platforms` names the platforms the store may take and how their ZIP is made:
  `html` (the release's `.html.zip`, or its web folder packed) or `runtime_bundle` (the web
  runtime, the cartridge under `game/` and an `index.html` with relative paths).
- Only a stable release of a ready platform, with a ZIP and complete metadata, goes out; a
  removal of the software takes the store link away.
- `publish :auto` sends on every publish. `:manual` keeps the publish *pending* (only the
  newest per software; an older pending one is skipped) until an admin sends it.
- Every publishing feed has a panel on the software's admin page: the title's state
  (published, outdated, not published, pending, refused, with the reason), the version up
  there with a link, *Publish* (the newest stable release now, whatever the mode), *Send
  pending* / *Drop pending*, and the metadata form with a preview of what it sends. The
  publish mode is the initializer's alone; the admin shows it, but does not change it. The
  Admin API has `GET/POST /feeds/KEY/publish`.
- A title the feed's `allowed_tags` / `denied_tags` keep out is never sent nor held, in
  either mode.
- Every call to the store is a `[warp_engine.indie2go]` JSON line of the Rails log (`event`
  `call`: endpoint, ids, HTTP status, the store's error and field, time, bytes, the refused
  answer), and every finished send a `delivery` line with the transaction (see *Feeds*).
- Every send is a line of the feed delivery log; a failed one keeps the store's HTTP status
  and message and can be sent again.

## Sync

Engines copy releases to one another (4.5; peers, directions and transports since
5.0). Each partner is a `WarpEngine::Feeds::Sync::Peer` (admin: *Sync Peers*; Admin API:
`sync_peers`), and sync runs in two directions, each switched on and filtered on its
own in the initializer:

```ruby
WarpEngine.configure do
  feed :sync, type: :sync do
    events true                         # false, true or :verbose
    event_retention_days 90

    outbound do                         # this engine pushes its releases to its peers
      enabled true
      software_switch :opt_out          # false (default), :opt_out or :opt_in
      allowed_softwares  %w[blessingofra* thread-of-ariadne]
      denied_softwares   %w[*-test]
      allowed_platforms  %w[c64 plus4 dos]
      denied_platforms   %w[electron]
      allowed_tags       %w[status:released category:game category:demo]
      denied_tags        %w[content:ai_generated]
      allowed_kinds      %w[package html docs]
      denied_kinds       %w[win_x64 mac_universal]
      allowed_channels   %w[stable]     # the default
      timeout            120            # seconds per request
    end

    inbound do                          # its peers may push their releases here
      enabled true
      allowed_platforms  %w[c64]
      denied_softwares   %w[*-test]
      allowed_channels   %w[stable]     # the default
      protect_local      true           # the default: sync never overwrites what our CI published
    end
  end
end
```

Both directions are off by default.

### Peers

A peer record describes both sides of one partnership:

- **outbound** (`outbound_enabled`): how its releases reach it — its `transport`
  (`http` by default), the transport's `transport_options` (`host` for `http`) and its
  `secret` (for `http`: the token the other engine issued for us), stored encrypted with
  a key derived from `secret_key_base`;
- **inbound** (`inbound_enabled`): the `sync` token this engine issued to it (*Issue
  inbound token* on its page, `POST /sync_peers/:id/inbound_token`, or
  `rake "warp_engine:sync:inbound_token[label]" FILE=…`), owned by the peer. It is shown
  once; the other engine stores it as the secret of the peer that points back here.

A `sync` token opens `POST /build/upload`, `POST /build/publish`, `POST /build/images` and
`DELETE /build/release` only, is always `unrestricted`, belongs to a peer and is never written to a pipeline. The
receiving side needs `application_tokens from: :database`.

A peer may narrow the outbound channels for itself (5.3, `allowed_channels`, the admin's
*Channels pushed to it*, `allowedChannels` in the Admin API): empty, it takes every channel
the global `outbound { allowed_channels }` lets go; filled, only those of them — it never
widens the global list. A release it holds back says so: *the beta channel is not in
Studio's channels*.

### Removals

A release soft-deleted here (the admin, the Admin API, the dev-release cleanup) is
removed on every outbound peer that would have got it: a `WarpEngine::Feeds::Sync::RemovalJob`
asks the peer's transport, logged as an outbound `remove` event. A soft-deleted
software goes the same way, without a version. What came here by sync is not passed
along. The `http` transport sends `DELETE /build/release?name=&version=` (no
`version`: the software); `rsync` carries no removals and logs the event `skipped`.

The receiving engine removes only what that peer pushed there (`origin` `sync` and its
`sync_peer_id`): never a release its own CI published or another peer pushed (409), and
the software too once no release of it is left. Nothing of it there is a 404, which the
sender logs as `skipped`.

### Pairing (5.3)

Instead of an administrator adding the peer and handing its token over, the engine that
wants to push may pair by itself through the Admin API's `sync_pairings` resource:

```ruby
WarpEngine.configure do
  feed :sync, type: :sync do
    inbound do
      enabled true
      pairing :anyone   # default :admin
    end
  end
end
```

With `pairing :anyone` every tool sign-in approved here gets the `sync:pair` scope beside
the ones it asked for. That scope opens `sync_pairings` and nothing else: `POST
/sync_pairings { label }` adds an inbound-only peer owned by the caller (`created_by`) and
answers its token once (`plainToken`); `GET`, `PATCH` (the label), `POST
/sync_pairings/:id/token` (a new token, the old one stops) and `DELETE` (soft, the token is
revoked) reach only the caller's own peers. An `admin:write` token may always pair. Pairing
gives no more than the `inbound` lists allow anyway; while inbound is off the resource
answers 409. The WarpEngine Toolbox pairs a local engine with a remote one this way, then
adds the outbound peer on the local side with the token.

### Outbound

After every publish of a release this engine made itself, the release goes to every peer
that takes outbound pushes, through `WarpEngine::Feeds::Sync::PushJob` on the host's job backend.
A release goes when:

1. its channel is in `allowed_channels` (only `stable` by default);
2. the per-software switch lets it (`software_switch :opt_out`: every software
   unless switched off on its admin page; `:opt_in`: none unless switched on);
3. neither its name (`*` wildcards) nor its category, platform or status is in
   a `denied_*` list;
4. on every axis with an `allowed_*` list it matches: the name *or* the
   category, the platform, the status. A software without a category or status
   matches no list of that axis.

The kind lists do not hold a release back; they choose its files. A platform's
required kinds always go. The files are the ones the CI uploaded, still in the release's
folder, plus `name-version.metadata.json` (`WarpEngine::Feeds::Sync::Package`); a file missing
under its own name (a software renamed since) comes from the path its release asset
records, and an unpacked kind whose zip is gone is zipped again. A peer that does not
answer is tried again, five times in all; a refusal on purpose (403: its inbound settings,
409: a newer or its own version) is logged as skipped, not as an error.

The images follow (5.3): once a release went through a transport that carries images
(`images?`: `http` and `rsync`), the software's gallery goes after it, and after every
change of a gallery (the `warp_engine.software_images` notification, a few seconds later
through `WarpEngine::Feeds::Sync::ImagesJob`) it goes on its own to the peers its newest release
would go to. Over `http` the gallery is a manifest of SHA-256 digests (`POST /build/images`):
the other side keeps what it has, names what it lacks, those files follow one by one (`POST
/build/images/upload`), then the manifest is applied — order, default image, and the images
it got by sync before and the manifest no longer has are unlinked. The images came by sync
get `origin` `sync` and are not sent on. Over `rsync` the gallery is mirrored into
`<path>/<name>/images/` with an `images.json` manifest.

### Inbound

A push with a peer's token is taken only while `inbound` is on, the peer is kept and
`inbound_enabled`, and the release passes the inbound lists: the name and channel when
a file is uploaded, the platform, category (from the uploaded metadata) and status at the
publish. A refusal answers 403 with the reason. With `protect_local` (the default) a
version this engine's CI published is not overwritten (409). The release is published
with `origin` `sync` and its `sync_peer`, so it is never pushed on: two engines may
push to each other.

A gallery push is taken while the peer may push here, the software is here (409 before
its first release) and some release of it passes the inbound lists. With `protect_local`
a gallery somebody set here (an image with `origin` `local`: the admin, the Admin API) is
left alone (409); changing a synced image here makes it `local`.

### Transports

How a package reaches a peer is its transport, a `WarpEngine::Feeds::Sync::Transport`. The
engine ships two:

- `http` (`WarpEngine::Feeds::Sync::Transports::Http`): another WarpEngine's `/build`
  endpoints; what it has is read from its public `GET /api/softwares/:name/builds`.
  Options: `host`, and the `token` it issued for us as the secret.
- `rsync` (5.1, `WarpEngine::Feeds::Sync::Transports::Rsync`): a file mirror over SSH, no
  catalog on the other side. A release lands in `<path>/<name>/<version>/` with the files
  the CI uploaded and `<name>-<version>.metadata.json`; files already there are
  replaced, others left alone; what is there is read with `rsync --list-only`. Options:
  `host`, `port` (22), `user`, `path` (must exist), `host_key` (a known_hosts line; empty
  takes the key the host shows first) and the private key (OpenSSH, no passphrase) as the
  secret. The host image needs the `rsync` and `ssh` programs (Debian: `rsync
  openssh-client`). A transport
names itself (`key`, `label`), describes its settings (`options`: the admin draws the
peer form from them) and implements `check`, `existing` and `deliver`. A host registers
its own:

```ruby
WarpEngine.configure do
  register_sync_transport :rsync, "MyStudio::RsyncTransport"
end
```

### Running it by hand

A new peer only gets the releases published after it was added. What it may be missing
is sent by hand, in one of two modes: the newest allowed release of each software, or
every allowed release, oldest version first (a *full sync*). A run either applies the
configured outbound filters or leaves them out (then every software goes with every kind
of file), sends the channels it is given, can be narrowed by software names, platforms,
categories and statuses (`WarpEngine::Feeds::Sync::Criteria`), and by default skips what the
peer already has (the transport's `existing`). Releases that came by sync are never sent.

- **Sync Runner** (admin page): peers, mode, channels, filters on or off, narrowings;
  *Preview* lists what would go and what is held back, *Run* queues the pushes.
- **A peer's page**: *Check connection*, *Push latest releases*, *Full sync*, a link to
  the runner.
- **A software's page**: its state per peer and direction, why its newest release would
  not go, *Push now*, its events. A release's page shows its origin and events.
- **Admin API**: `POST /sync_peers/:id/push`, `POST /sync_peers/run` (`peerIds`), with
  `all`, `filtered`, `channels`, `softwares`, `platforms`, `categories`, `statuses`,
  `skipExisting` and `dryRun`; `GET /softwares/:softwareId/sync_status` and
  `GET /softwares/:softwareId/sync_events`.
- **rake**:

```bash
bin/rails "warp_engine:sync:push[other-engine]"                # newest allowed release of every software
bin/rails "warp_engine:sync:push[other-engine,mygame]"         # of one software
ALL=1 bin/rails "warp_engine:sync:push[other-engine]"          # full sync
ALL=1 FILTERED=0 CHANNELS=stable,beta bin/rails "warp_engine:sync:push[other-engine]"
PLATFORMS=c64,plus4 DRY_RUN=1 bin/rails "warp_engine:sync:push[other-engine]"
FORCE=1 ALL_PEERS=1 bin/rails warp_engine:sync:push             # every outbound peer, send again what they have
bin/rails "warp_engine:sync:check[other-engine]"               # does the other side take us
FILE=/run/secrets/token bin/rails "warp_engine:sync:inbound_token[other-engine]"
```

With `events` on, every push and every inbound publish is a `WarpEngine::Feeds::Sync::Event`, linked
to its peer, software and release (admin: *Sync Events*; Admin API: `sync_events`);
`:verbose` logs the releases a filter held back too. `WarpEngine::Feeds::Sync::EventPruneJob`
deletes the events older than `event_retention_days`; the engine does not schedule it,
add it to the host's recurring tasks (or run `rake warp_engine:sync:prune`).

Sync copies releases, nothing else: deleting a release, editing a software in the
admin, its images and the runtimes are not carried over.

## Forks

Anyone may make their own version of a game: the developer tools clone the
software's source repository, give it a new name and a new `origin`, and
connect it to an engine of the forker's choice. The engines link the fork and
its parent.

**The source.** A software has plain links (`SoftwareLink`) and at most one
source (`SoftwareSource`): the git repository, with an optional `ref`. The
metadata's `repo` becomes the source, and so does the repository a scaffold
creates. `WarpEngine::Catalog::SourceVerifyJob` runs `git ls-remote` with every
credential turned off and stores whether the source is `public`; the engine
needs `git` for it. A software is offered for forking (`forksAllowed` in the
catalog) when its `forks_allowed` switch is on (the default) and its source is
public.

**A fork's parent** comes in the metadata, flat so a Lua header can carry it
too (a tic80 repo may also keep a `we.metadata.json` beside its header: its keys, `web`
and a nested `fork_of` among them, win over the header's): `fork_of_engine` (the parent engine's base URL), `fork_of_name`, and
optionally `fork_of_version` and `fork_of_repo`; a JSON metadata may nest them
as `fork_of: { engine, name, version, repo }`. `forks_allowed: false` turns
forking off.

**Linking engines.** After a fork is published, the engine tells the parent's
engine (`POST <parent>/api/forks` with its own URL and the fork's name) — only
when it announces, is not a local engine and has a public address. The parent
reads the fork back through the child's `GET /api/software` and records it as a
`WarpEngine::Feeds::Forks::SoftwareFork` only when the fork really names one of its softwares; it
waits as `pending` for an administrator (*Forks* in the admin, or
`forks` in the Admin API) unless the moderation is `:auto`, and
`warp_engine.fork_announced` (with `software_fork` and `software`) is instrumented
so the host can tell someone. `WarpEngine::Feeds::Forks::RecheckJob` verifies the links
again and marks the vanished ones `gone`.

```ruby
WarpEngine.configure do
  feed :forks, type: :forks do
    engine_url "https://games.example"   # default: site_url
    announce true                        # tell parents about our forks
    accept_announcements true            # take announcements of forks of ours
    moderation :pending                  # or :auto
    denied_engines %w[spam.example]
    # announcements_per_hour 30, recheck_days 7, timeout 15
    # allow_private_engines true         # two engines on one machine, for trying it out
  end
end
```

Schedule the checks with your job backend, e.g. Solid Queue's `config/recurring.yml`:

```yaml
warp_engine_source_verify:
  class: WarpEngine::Catalog::SourceVerifyJob
  schedule: every day at 4am
warp_engine_fork_recheck:
  class: WarpEngine::Feeds::Forks::RecheckJob
  schedule: every day at 5am
```

## ActivityPub

The catalog on the fediverse (Mastodon, Pleroma, Misskey…): every visible software gets an actor of
type `Service`, `@<name>@<domain>`, that posts a `Note` when a new stable or beta version is
published; the catalog's own actor (`@catalog@<domain>`, type `Application`) boosts every post and
can follow other WarpEngines. Off by default:

```ruby
WarpEngine.configure do
  feed :activity_pub, type: :activity_pub do
    enabled true
    software_url "https://games.example/catalog/%{name}"   # where a post and a browser go
    reserved_handles %w[games]                             # handles no software may take
    # base_url / domain        default: the host's site_url and its host
    # channels %w[stable beta] what gets posted (dev never)
    # note_template "..."      the post: %{title} %{version} %{platform} %{beta} %{summary} %{notes} %{desc} %{url} %{play_url} %{hashtags}; a line whose placeholder is empty is left out
    # hashtags %w[retrogaming] added to every post (a software adds its own: see below)
    # blocked_domains %w[spam.example]
    # inbox_requests_per_minute 120, delivery_retention_days 30, timeout 10
    # follow_engines true      take the posts of the engines the catalog follows
    # on_reply { |reply| ... } what gets a reply to a post (default: replies are dropped)
  end
end
```

**Handles.** The software's name, downcased, when it is a valid handle (letters, digits, `_`, and `-` or `.` inside; at
most 64) and not reserved (`catalog`, `admin`, `ap` and the configured ones); otherwise an
administrator sets one on the actor, and until then the software is not on the fediverse. The
actor's address is built from its id (`/ap/actors/:id`), so a renamed handle keeps the followers.

**What is posted.** One `Create` per version of a stable or beta release of a software whose status
is visible; publishing the same version again sends an `Update`; a removed release sends a `Delete`
(the post answers 410 with a `Tombstone`), a removed software deletes its actor. The `Note` carries
the engine's own terms (`we:software`, `we:version`, `we:channel`, `we:platform`, `we:playUrl`,
`we:imageUrl`, `we:assets`, `we:notes`; context at `/ap/context.jsonld`), the cover as an
attachment, and the newest post is pinned (`featured`). Requests are signed with draft-cavage HTTP
Signatures (rsa-sha256). Delivery is a job per inbox (`HailingFrequencies::DeliveryJob`, retried
on network errors, 429 and 5xx), logged in `HailingFrequencies::Delivery` and the feed log;
`Feeds::ActivityPub::PruneJob` removes the log older than `delivery_retention_days` (schedule it).

**Where it is kept.** The engine keeps no fediverse table of its own: actors, followers, posts,
reactions, deliveries, blocked domains and the follows of other engines live in the tables of the
`hailing_frequencies` gem (`hf_*`, see its README), which the engine depends on. Its actors carry an
`owner_ref` of `warp_engine:software:<id>` or `warp_engine:instance` and their own address (`uri`,
`/ap/actors/:n`), so the gem's own paths do not serve them and the host's actors (`/fedi`) sit beside
them in the same tables; a handle is unique on the domain across both. Each actor's key is sealed by
the gem (`HailingFrequencies::Configuration#key_sealer`). The engine adds its `domain` to the gem's
`domains` when the host did not, and deliveries follow the gem's HTTP settings (`user_agent`,
`allow_private_hosts`).

**What is taken.** Signed `Follow` (answered with `Accept`, `Reject` for an actor turned off),
`Undo`, `Like` and `Announce` of our posts (only counted), `Delete` of an account (its follows and
reactions go). Replies and anything else are dropped. A blocked domain (configured, or a
`domain` block of the gem, `HailingFrequencies::Block`; subdomains too) gets 403, and a domain over
the inbox limit 429.

**Following other engines.** The catalog actor follows another engine's catalog actor
(`bin/rails "warp_engine:activity_pub:follow[catalog@other.example]"` or the Admin API); the other
side must answer `/.well-known/warp-engine`. Its posts become `RemoteRelease` records (inbound
posts of kind `feed` in the gem's `hf_inbounds`) — links only,
the files stay there — listed at `GET /api/remote_releases` unless an administrator hides them.

**Existing catalog.** `bin/rails warp_engine:activity_pub:backfill` (`DRY_RUN=1` to list) writes the
posts of the releases already published, without sending them, so the outbox is full and the newest
is pinned when the first follower comes.

**Replies.** A reply to a post (a `Note` whose `inReplyTo` is one of ours) is never kept by the
engine. When the host sets `on_reply`, a job calls it with a `WarpEngine::Feeds::ActivityPub::Reply`:
the `software` (name) and its `title`, the `note_url` it answers, the reply's `url`, its `author`
(`user@host`) and `author_url`, its `text` (plain, at most 2000 characters) and `published_at`. The
host decides where it goes (a feedback desk, a moderation queue); an error of the handler is logged.
Blocked domains and the inbox rate limit apply as to every activity.

The catalog API gives each software its address and its echo as
`fediverse: { handle, url, followers, likes, boosts }` (`null` without an actor): how many follow
the actor, and how many likes and boosts its posts got. The Admin API manages it under `/ap_actors`, `/ap_notes`, `/ap_deliveries`,
`/ap_blocked_domains`, `/ap_remote_follows` and `/ap_remote_releases` (409 while off).

`/.well-known/nodeinfo` links the NodeInfo 2.1 document (`/ap/nodeinfo/2.1`: the software, its version,
how many actors and posts), so fediverse directories and servers can tell what kind of server this is.

**The host's web server** must send `/.well-known/webfinger`, `/.well-known/nodeinfo` and `/ap/` to the engine.

## Public API

| Endpoint | Purpose |
| --- | --- |
| `GET /api/service` | What this deployment is: version, whether the catalog gates, how to sign in (or that you cannot), and its feeds (directories with their addresses among them) |
| `GET /api/software` | The catalog with releases, assets, links, download counts, an optional `category` and an `access` block — whole, or one page at a time; see *Paging and filters* |
| `GET /api/software/facets` | How many softwares each status, platform, category and tag value would show under the other filters |
| `GET /api/software/vocabulary` | The statuses, categories and named tags this catalog uses, with labels and display order; `lang` asks for the labels in another language |
| `GET /api/software/highlighted` | The currently highlighted title |
| `GET /api/builds` | Expected asset kinds per platform (build matrix) |
| `GET /api/softwares/:name/builds` | Actual vs. missing build assets per release |
| `GET /api/softwares/:name/forks` | The forks of a software: its children here and the announced forks an administrator let through; see *Forks* |
| `GET /api/remote_releases?limit=` | The releases of the engines this one follows over ActivityPub (links only, newest first); see *ActivityPub* |
| `POST /api/forks` | Another engine announces a fork of one of our softwares (404 unless `accept_announcements`); see *Forks* |
| `GET /api/image/:id` | Serves images — **the host's endpoint**, see *Images* |
| `GET /api/download?path=` | Serves an artifact and logs a download record |
| `GET /file/*path` | Serves static build output (web-playable games, docs) |
| `POST /api/auth/device` | Starts a device sign-in; returns the code pair (404 without a client identity) |
| `POST /api/auth/device/token` | Polls a device sign-in for its token |
| `DELETE /api/auth/token` | Revokes the bearer token on the request (signing out) |

Each release lists its assets as `kind` and `path`; an asset of a download-only kind
(the `cli_*` kinds) also has `"launch": false`, which a client reads as "install it, do
not start it". The envelope's `api` is 4 since this flag.

Every read endpoint accepts an optional `Authorization: Bearer …`; none requires
one. What it changes is what the access policy is asked about — an anonymous
caller is a normal, supported caller.

### Paging and filters

`GET /api/software` answers in an envelope:

```json
{ "api": 2, "page": 1, "perPage": 48, "total": 131, "totalPages": 3, "nextPage": 2,
  "softwares": [ { "software": { ... }, "releases": [ ... ], "access": { ... } } ] }
```

`api` is the shape version of the JSON (`WarpEngine::API_VERSION`), separate from the
engine's version: it changes when the shape does, and a cached copy carries it where a
response header cannot follow. **Without `page` the whole catalog comes back** in that
envelope, which is what every reader before API version 2 finds under `softwares`; with
`page` (from 1) it is one page of `per_page` entries — `catalog_page_size` when unsaid,
never more than `catalog_max_page_size` — and `nextPage` is null on the last one.

Filters narrow the catalog before it is paged: `status=released,demo`, `platform=c64`,
`category=puzzle`, `tag[origin]=adaptation` (see *Named tags*), `q=ra` (title and name), `owner_id=7`, and a tag
rule — `allow=status:released,status:archived`, `deny=content:ai_generated`, or else
`audience=clients` for the rule the host set (see *Audiences*), and `product=impostor` for the
variants of one program (see *Products*); `sort` is `title` (default),
`updated` or `newest`. `/api/software/facets` takes the same filters and answers how many
softwares each value would show given the *other* filters, and `/api/software/vocabulary`
says what the status, category and tag keys mean, and which rule `audience=clients` applies.

### Products

One program on several platforms is one **product**: its variants are separate softwares
(own repo, platform, releases), and every one but the main variant names the main one in
its metadata:

```json
{ "name": "impostor-c64", "product": "impostor" }
```

A software without `product` is a product of its own (the main variant needs nothing).
The value always names the main variant, no chains; only the softwares of the main
variant's owner join it, and a publish naming a main variant not yet in the catalog keeps
the key with a warning in the log (the variants link once it arrives). Sync carries the key
with the metadata; the receiving engine links by its own catalog. Every catalog entry
carries `product` — the variants the caller may see, the main one first, read in one query —
or `null` with fewer than two:

```json
"product": { "key": "impostor", "title": "Definitely not an Impostor",
  "softwares": [ { "name": "impostor", "title": "Definitely not an Impostor", "platform": "tic80", "latestVersion": "1.0" },
                 { "name": "impostor-c64", "title": "Definitely not an Impostor C64", "platform": "c64", "latestVersion": "1.2.0" } ] }
```

### Named tags

A host can declare named tags: properties with a closed list of values, of which a
software carries at most one each. The engine declares two itself, `status` and
`category`; the rest are the host's.

```ruby
WarpEngine.configure do
  tag :origin, label: "Origin", description: "Is the game an original idea or an adaptation?" do
    value :original,   label: "Original idea", badge_label: "Original",   abbr: "ORIG"
    value :adaptation, label: "Adaptation",    badge_label: "Adaptation", abbr: "ADPT"
  end
end
```

A value has its full `label`, a `badge_label` (one word or a hyphenated word, at most 14
characters; the label by default), an `abbr` (1–4 printable ASCII characters for
40-column and text screens; the key's first letters by default) and an optional `badge`
style hint. A tag may be `required: true` (a software cannot be saved without a value) and
have a `default:` (what a new software gets).

```ruby
WarpEngine.configure do
  tag :category, label: "Category" do       # replaces the engine's category in its place
    value :game,  label: "Game"
    value :store, label: "Store"
  end
  remove_tag :status                        # a catalog without statuses
end
```

The builtin `status` and `category` keep their own fields in the catalog API (`status`,
`category`, the vocabulary's `statuses` and `categories`); `tags` everywhere below means the
host's own tags. The tags are the `software_taggings` table, one row a software and tag
(`WarpEngine::Catalog::SoftwareTagging`); `Software#tags` reads them as
`{ "origin" => "adaptation" }` and `Software#tags=` sets the tags it names, a blank value
removing one.

- **Publish**: `"tags": { "origin": "adaptation" }` in the metadata (a Lua header:
  `-- tags: origin=adaptation, content=handwritten`) sets the tags it names and keeps the
  rest. A tag or value this engine does not declare is left out with a warning in the log,
  and `/build/check` reports it as a warning, so a game publishing to several engines does
  not fail on one.
- **Catalog API**: a software's `tags`; `vocabulary` lists the `tags` with their values
  (`key`, `label`, `badgeLabel`, `abbr`, `badge`, `position`, `count`); `tag[origin]=original,adaptation`
  filters (values of one tag: any; several tags: all; `none`: no value of the tag), and
  `facets` counts each tag's values under the other filters (no value under the empty key).
- **Admin**: a select per tag on the software form, a *Tags* column and filter, a *Tags*
  page with the counts and the values no longer declared; the Admin API's `tags` field
  (`null` removes one) and its `tag=origin:adaptation` list filter.
- **Feeds**: the directory index's `tags` field (the abbreviations), an Atom `category`
  per value (`scheme="tag:origin"`), the ActivityPub `we:tags` term and, with
  `activity_pub { hashtag_tags :origin }`, a hashtag of the badge label; sync lists
  `allowed_tags` / `denied_tags` take `tag:value` pairs.
- `rake warp_engine:tags:check` lists the softwares missing a value and the values no
  longer declared (a tag taken out of the configuration keeps its rows, which nothing serves).
- `internal: true` keeps a tag to the host: the admin, the publish metadata, the metadata
  schema and the feeds' `allowed_tags` / `denied_tags` see it; the catalog API, its
  vocabulary and filters, the badges and the public feeds do not. Use it for decisions
  such as which partner store a title goes to:

  ```ruby
  tag :publish_indie2go, label: "Publish to Indie 2 Go", internal: true do
    value "true", label: "Yes"
  end
  ```

### Languages

`locales` names the languages of the catalog, the default one first. Without it the catalog is
English only.

```ruby
WarpEngine.configure do
  locales :en, :hu

  tag :origin, label: { en: "Origin", hu: "Eredet" },
               description: { en: "An original idea or an adaptation?", hu: "Eredeti ötlet vagy átirat?" } do
    value :original,   label: { en: "Original idea", hu: "Eredeti ötlet" }, badge_label: { en: "Original", hu: "Eredeti" }
    value :adaptation, label: { en: "Adaptation", hu: "Átirat" }
  end
end
```

- Every text of a tag is a string (the same in every language) or a text per language. A
  language without a text reads the default one. Call `locales` before the tags. `status` and
  `category` of the engine have their names in English and Hungarian. An `abbr` is one for all.
- `GET /api/software/vocabulary?lang=hu` answers in that language, and `lang` of the answer says
  which one it is; an unknown language gets the default. `GET /api/service` lists them:
  `"languages": { "default": "en", "available": ["en", "hu"] }`.
- The admin has the same languages, as far as it has texts in them (see *The language of the
  admin*). What people write about a software (`desc`, `story`, notes) has one language.

### Audiences

Which softwares go where is a rule over the tags, per audience:

| Audience | Gates |
|---|---|
| `public` | every public feed — Atom, ActivityPub, the directories, Assembly64 (`Catalog::PublicRule`) |
| `clients` | what a store engine lists by default, and the vocabulary's `defaultVisible` of a status |

```ruby
WarpEngine.configure do
  audience :public,  deny: %w[status:demo]
  audience :clients, deny: %w[status:demo], allow: %w[category:game category:tool]
end
```

A rule is an `allow` and a `deny` list of `tag:value` entries (`Catalog::TagRule`; `none`
as the value is "no value of the tag"): within one tag the `allow` entries are
alternatives, across tags all must hold, and one `deny` match keeps a software out. The
engine's default denies `status:development` while the catalog has that status, and lets
everything through on a catalog without it. The rules are the initializer's alone; the
Admin API's `audiences` resource only reads them.

A feed narrows itself with its own `allowed_tags` / `denied_tags` (directories, Atom,
Assembly64), which replace the `public` rule for it; the release channel, a removed title,
the access policy and the gate keep holding. A store engine never reads the tags: it asks
`/api/software?audience=clients` (or passes the `allow` / `deny` lists its config names),
and the catalog applies the rule in force — so a store works the same on a catalog with no
status or category at all.

### `WarpEngine-Version`

Every response above carries the engine's version in a `WarpEngine-Version` header, so a
client can branch on the engine's age without a round trip to ask:

```
$ curl -sI https://teletypegames.org/api/software | grep -i warpengine
WarpEngine-Version: 0.5.0
```

Set before the action runs rather than after, which means an error response carries it
too — a client needs the version most when something came back wrong. The name is
`WarpEngine::VERSION_HEADER`, so nothing spells it out twice.

## Admin integration

The host owns the single ActiveAdmin instance — authentication (Devise),
theme and the `/admin` routes. WarpEngine appends its resource files to
`ActiveAdmin.application.load_paths` and registers its own stylesheet and script
(`warp_engine/admin.css`, `warp_engine/admin.js`: the file manager, its picker
for release-asset paths, the quick links), so its pages work in any host. They
are under the menu parent `WarpEngine`, grouped with ActiveAdmin's own nested
menus (`WarpEngine::Admin::Menu`): *Softwares* first, then *Catalog*, *Platform*,
*Feeds*, *Access* and *System*, each a submenu; a group with no page to show is
left out. A host page joins a group with
`menu parent: WarpEngine::Admin::Menu.parent(:catalog)`, or sits on the menu itself
with `parent: WarpEngine::Admin::Menu::ROOT`. A host theme that styles only the first
dropdown level should give the nested one (`#tabs li li.has_nested > ul`) the same
look. They use no emoji (icons are inline SVG from
`WarpEngine::Admin::Icons`) and take their colors from the host theme's
`--c-*` custom properties (RGB triplets, as `--c-accent: 21 128 61`), with light
defaults when the host defines none — a host theme that switches those for dark
mode switches the engine's pages too. What to copy into a new host:

- if you generate apipie docs, add
  `"#{WarpEngine::Engine.root}/app/controllers/**/*.rb"` to your
  `api_controllers_matcher`;
- on **ActiveAdmin 4**, which has no stylesheet and script registry, link the two
  files yourself: copy ActiveAdmin's `app/views/active_admin/_html_head.html.erb`
  into the host and add

  ```erb
  <%= stylesheet_link_tag "warp_engine/admin" %>
  <%= javascript_include_tag "warp_engine/admin", defer: true %>
  ```

  after its `active_admin` stylesheet. Without them the pages work, but the file
  manager and the asset path picker are unstyled and without their script.

### The language of the admin

The admin pages of the engine are in English and Hungarian. Each person chooses with the
link in the utility menu; the choice (`?admin_lang=hu`) is kept in the cookie `we_admin_lang`.
Without a choice the browser's `Accept-Language` decides, then the first of `locales`. With a
single language there is no link. `WarpEngine::Admin::Language` sets `I18n.locale` for every
ActiveAdmin controller, the host's own pages and the sign-in page included, so a host page only
needs its texts in the host's locale files; labels in a class body (`menu`, `scope`, `filter`) have
to be procs or symbols, or they keep the language the application started in.

- A controller of yours outside ActiveAdmin joins with `include WarpEngine::Admin::Language`.
- Another language is a locale file of the host with the keys of the engine's
  `config/locales/en.yml`, `warp_engine.admin.language_name` among them, and the language in `locales`.
  A missing text is shown in English.
- A host overrides any text under `warp_engine.admin` in its own locale files.
- `rails-i18n` comes with the engine for dates, numbers and validation messages.
- The answers of the API and what the services report (why a publish was refused, the result of a
  sync check, the OpenAPI document) stay English.

**SysInfo (1.13, a tree since 2.1).** The *WarpEngine → ℹ️ SysInfo* page shows the
engine as it runs, as one tree: engine, publishing, adapters, client sign-in, CI, platforms,
feeds, Admin API and additional resources, every line with a status — *error* (needs
fixing), *warn* (works, with a catch), *ok*, *info* and *off* (switched off on purpose) —
and a branch takes the worst below it. Branches with a problem open by themselves; the
page counts each status (a click shows only the problems), searches labels and values,
expands or collapses everything and remembers what was open. Above the tree the catalog
in numbers: softwares by status, releases, downloads today and in 30 days, feeds.
It is computed on every request (`WarpEngine::Admin::SysInfoService`, the tree as `#tree` of
`SysInfo::Node`), secrets show only as *set* or *not set*, and the page brings its own
styles, so it looks the same in any host.

**Live checks.** The page asks the CI server who its API token belongs to (`ping` of
the CI adapter: `GET /api/user` on Woodpecker, `GET /api/v4/user` on GitLab, 3 s to
connect, 5 s to answer) and shows the answer, or the error, with its time. A switch
on the page turns them off for one view (`?live=0`); the host turns them off for good:

```ruby
WarpEngine.configure do
  sys_info_live_checks false
end
```

## Admin API

What the ActiveAdmin resources do — the catalog with its releases, assets, links
and images, the audience rules, platform links, download
statistics, CI repositories, the artifact store and the application tokens — is also a
JSON API. It is **off by default**; a host turns it on in the initializer:

```ruby
WarpEngine.configure do
  admin_api do
    enable

    token_owner      "AdminUser"           # default: the application_tokens owner
    resources        :all                  # or :softwares, :releases, :downloads
    # read_only                            # GET only, the rest answers 405 (default: off)
    page_size        50
    max_page_size    200
    # rate_limit     300, per: 1.minute    # per token, Rails.cache (default: none)
    # public_openapi                       # the document needs no token (default: it does)
    # docs_ui                              # a Redoc page at /api/admin/v2/docs (default: off)
    # mcp                                  # MCP at /api/admin/v2/mcp (default: off)
    exclude_from_mcp :application_tokens, :device_grants
    authenticator    :application_token    # or ->(request) { WarpEngine::Admin::Api::Principal.new(...) }
  end
end
```

- **Authentication**: `Authorization: Bearer <application token>` carrying admin
  scopes — `admin:read` (every GET), `admin:write` (every write), `admin:tokens`
  (the token and device-sign-in resources, reading included). Only a token whose
  owner is the admin owner class may hold them. A token can grant no admin scope
  it lacks, no `unrestricted`, and no expiry past its own.
- **Shape**: camelCase JSON; a list is `{ data: [...], meta: { page, perPage,
  total, totalPages, nextPage } }`, one record `{ data: {...} }`; errors are
  `{ error, details? }` with 400/401/403/404/405/409/422/429/502/503. Deleting does
  what the admin does (the record is destroyed; a token is revoked). The last
  write wins, as in the admin; there are no batch operations.
- **Discovery**: `/api/service` carries an `admin` key (null while off) with the
  addresses; `GET /api/admin/v2/me` tells a token what it may use.
- **OpenAPI**: `GET /api/admin/v2/openapi.json` (or `.yaml`) is generated from
  the same registry that routes the requests, so it describes exactly what this
  host serves: disabled resources, write operations under `read_only` and parts
  without CI or client sign-in are left out. Each operation carries
  `x-required-scope`.
- **MCP**: with `mcp` in the `admin_api` block and `gem "mcp"` in the host's Gemfile
  (the engine refuses to boot without it), `POST /api/admin/v2/mcp` is a stateless
  Streamable HTTP MCP server. Every operation is a tool of the same name as its
  `operationId`, with the same JSON Schema for input and the same answer as
  structured content; `tools/list` shows only what the token may call. Uploads and
  the `mcp_exclude` resources stay out — a new plain token has no business in a
  model's context.
- **Audit**: every successful write instruments `warp_engine.admin_api.write`
  with the principal, the operation and `via: :http` or `:mcp`.

```sh
claude mcp add --transport http warp-admin https://example.org/api/admin/v2/mcp \
  --header "Authorization: Bearer $TOKEN"
```


### The reference on SysInfo (4.8)

While the Admin API is on, the SysInfo admin page has an *Admin API reference*
section below the configuration tree: the OpenAPI document drawn by the engine's
own template (`WarpEngine::Admin::ApiReference`), in the admin's look, light and dark.
Operations are grouped by resource and filterable; each one opens to its
parameters, request body, success response and errors, the scope it needs and a
`curl` line to copy. Types link to the schemas, listed at the end. Nothing is loaded
from outside.

The *Admin API* group of SysInfo links `openapi.json`, the docs page (`docs_ui`)
and, while the document is public (`public_openapi`), the host's page that shows it
to everyone:

```ruby
admin_api do
  enable
  public_openapi
  docs_ui
  public_docs_url "/api/swagger?spec=Admin%20API"
end
```

## Local engines and `/.well-known/warp-engine` (5.2)

`GET /.well-known/warp-engine` (public) tells a developer tool what answers at an
address before it signs in:

```json
{ "engine": "warp-engine", "version": "5.2.0", "api": 2, "name": "Local",
  "profile": "local", "signIn": ["token-file"], "adminApi": "/api/admin/v2",
  "admin": false, "sync": { "inbound": false, "target": "https://games.example.org" } }
```

- `profile` — `server` (the default: a catalog people sign in to with the tool sign-in) or
  `local` (one developer's machine; the tool reads a token file instead);
- `adminApi` — the Admin API prefix, `null` when it is off; `admin` — whether an ActiveAdmin
  UI is loaded;
- `sync.inbound` — whether this engine takes syncs; `sync.pairing` (5.3) — who may pair
  (`admin`, `anyone`, `null` while inbound is off); `sync.features` — what this engine's
  sync knows (`peer-channels`, `images`, `pairing`); `sync.target` — the engine this one means
  to sync to, so a tool can offer the pairing.

```ruby
WarpEngine.configure do
  profile :local
  sync_target "https://games.example.org"
end
```

[engines/warp-engine-local](https://git.teletypegames.org/engines/warp-engine-local) is such a
host: one container, SQLite, a token file, the admin web UI optional.

### Local providers: a git server and CI beside the engine (5.4)

A local engine can start a git server and a CI next to itself and wire them in, without a person
signing in anywhere:

```ruby
WarpEngine.configure do
  local_providers do
    enable
    engine_url "http://warp-engine-local:7470"   # where the providers reach this engine
    scm_port 7471                                # the git server on 127.0.0.1
  end
end
```

The engine talks to the Docker Engine on its socket (`/var/run/docker.sock`, mounted into its
container; `WarpEngine::Local::Runtime::Docker`, no gem needed) and runs each
`WarpEngine::Local::Provider` in labelled containers on one network (`warp-local`):

| Provider | Role | Containers | Set-up |
| --- | --- | --- | --- |
| `gitea` | `scm` | `warp-local-gitea` (Gitea 1.27.3, 127.0.0.1:`scm_port`) | an administrator, the `games` organisation, the engine's API token and a push user, all with generated passwords |
| `woodpecker` | `ci` (needs `scm`) | `warp-local-woodpecker`, `warp-local-woodpecker-agent` (v3.20.1) | an OAuth app on the git server, the engine's sign-in (no browser), the `gitea_token` global secret; pipelines from `/build/config` |

While a provider is `ready`, the SCM and CI seams answer with its adapter
(`WarpEngine.scm` → `Scm::Gitea` on the internal address, `WarpEngine.ci` → the configured
`ci :woodpecker` adapter pointed at the local server), so `POST /softwares/scaffold` and the
served pipelines use them without a restart. The pipelines clone the git server's public address
through a git `insteadOf` rule and upload to `engine_url`. Starting takes a while (image pulls),
so it runs in a `WarpEngine::Local::Task` (`WarpEngine::Local::TaskJob`) with a step log.

The Admin API (only while the providers are available):

| | |
| --- | --- |
| `GET /local_providers` | the providers, their role, state and message |
| `POST /local_providers/:key/enable` · `/disable` | `202` with a task; enabling starts what it needs first, disabling stops what needs it |
| `DELETE /local_providers/:key?purge=true` | removes the containers (with `purge` the volumes and secrets too) |
| `GET /local_providers/:key/credentials` | the generated administrator sign-in (`admin:tokens`) |
| `GET /local_tasks/:id` | the state, the steps and the result |
| `POST /softwares/:id/local_ci` | `202`; turns the providers on, gives the software its repository, CI and CI token (`ScaffoldService#connect`), and the result names `pushUrl` (the push user's token in it) and `remoteName: "wplocal"` |
| `DELETE /softwares/:id/local_ci` | stops the CI for the software; the repository stays |

`name_prefix` (5.5, default `warp-local`) starts the container and volume names, and
`network` names the docker network the providers join, so a second engine on the same machine
(the example stack: `name_prefix "warp-example"`, `network "warp-example"`) keeps its own. Without
a tool, the same work from the command line, waiting and printing the steps:

```sh
bin/rails warp_engine:local:status
bin/rails "warp_engine:local:enable[woodpecker]"      # the git server first, then the CI
bin/rails "warp_engine:local:credentials[gitea]"      # URL=, USER=, PASSWORD=
bin/rails "warp_engine:local:disable[gitea]"          # stops the CI with it
PURGE=1 bin/rails "warp_engine:local:remove[gitea]"   # containers, volumes and secrets
```

The runtime stops and removes only containers with the `org.teletypegames.warp-engine.local`
label; a container made from another spec (a newer image, changed settings) is replaced on the
next enable. A host registers its own component with `WarpEngine::Local::Providers.register`.

### Other databases

The migrations are written for MySQL. On SQLite (and PostgreSQL) the MySQL-only column options
`unsigned` and `auto_increment` are accepted and left out (`WarpEngine::PortableMigrations`), so
the same migrations run there; the `charset`/`collation` table options are ignored by those
adapters anyway.

## Modules and layers

The engine is organised by module first, layer second:

```
app/modules/
  core/              WarpEngine itself: base classes, errors, configuration, storage, the engine
  catalog/           WarpEngine::Catalog: software, releases, assets, downloads, images
  platform/          WarpEngine::Platform: platforms, runtimes, /play
  publish/           WarpEngine::Publish: /build/*, uploads, removals, asset coverage
  ci/                WarpEngine::Ci: CI repositories, Woodpecker/GitLab, SCM adapters
  access/            WarpEngine::Access: access policy, application tokens, device sign-in
  clients/           WarpEngine::Clients: store engines, client configs, the store registry
  local/             WarpEngine::Local: local providers and tasks
  admin/             WarpEngine::Admin: the Admin API and the ActiveAdmin pages
  feeds.rb           WarpEngine::Feeds: the feed types, dispatch, validation
  feeds/
    shared/          WarpEngine::Feeds itself: Base, Delivery, DeliveryLog, Inbound, FeedDelivery, RefreshJob
    wecp.rb          WarpEngine::Feeds::Wecp: the catalog API (WECP)
    directory.rb     WarpEngine::Feeds::Directory: file folders for the retro machines
    directory/
    assembly64.rb    WarpEngine::Feeds::Assembly64: the Assembly64 search API
    assembly64/
    sync.rb          WarpEngine::Feeds::Sync: releases copied between engines
    sync/            its peers, events, transports, jobs and admin
    forks.rb         WarpEngine::Feeds::Forks
    forks/
    activity_pub.rb  WarpEngine::Feeds::ActivityPub
    activity_pub/
  catalog.rb …       a module itself, beside its folder
```

A feed type is a module of its own under `feeds/`: `feeds/TYPE.rb` is the feed class
(options, `validate!`, `descriptor`, `draw_routes` or `sync!`, and the type's settings as
class methods: `Feeds::Sync.outbound?`, `Feeds::ActivityPub.enabled?`), and `feeds/TYPE/`
holds its layers. `feeds/shared/` is what all feeds share, loaded into `WarpEngine::Feeds`
the way `core/` is loaded into `WarpEngine`.

Inside a module the folders are its layers, each loaded into the module's namespace
(`app/modules/catalog/services/download_service.rb` is `WarpEngine::Catalog::DownloadService`,
`app/modules/feeds/sync/jobs/push_job.rb` is `WarpEngine::Feeds::Sync::PushJob`):

| Layer | Holds | Loaded by |
|---|---|---|
| `controllers` | HTTP only: parse, call one service, render | Rails (reloadable) |
| `models` | data rules: associations, validations, scopes | Rails |
| `repositories` | every query of a model (`Catalog::SoftwareRepository`) | Rails |
| `services` | one use case each, `*Service` | Rails |
| `serializers`, `dtos`, `forms`, `jobs`, `concerns` | what their names say | Rails |
| `lib` | code that is not reloaded: DSLs, adapters, the engine class | the gem's own Zeitwerk loader |
| `active_admin` | the ActiveAdmin pages | ActiveAdmin's `load_paths` |

Only `models` and `repositories` call a model class (`Software.where`, `Peer.create!`); everything
else asks a repository, the rake tasks (`lib/tasks`) too. A repository is an instance over an optional narrower scope
(`Catalog::ReleaseRepository.new(software.releases)`), and its class answers for a default
instance (`Catalog::SoftwareRepository.find_kept_by_name!("pong")`). Which module may refer to which
is listed in `WarpEngine::LayerCheck::DEPENDENCIES` (a feed type is `feeds/TYPE`, the shared part `feeds`). `rake warp_engine:layers:check` (`RULE=layers|queries|modules`)
checks all three rules, and the engine's own specs run it.

## Upgrading to 20.7

No migration, and nothing changes for a catalog in one language, except that the gem depends on `rails-i18n`: run
`bundle install`. Set `config.i18n.available_locales` if you do not want the locales of every language loaded.

- New: `locales`, texts per language in `tag` and `value`, `lang` on the vocabulary, `languages` in `/api/service`
  (see *Languages*). The catalog's `api` is **16**.
- The admin is in Hungarian too (see *The language of the admin*) when `locales` has `:hu`.
- `label`, `description` and `badge_label` of a `WarpEngine::Catalog::Tags::Tag` and `Value` take a language and are
  the default one's without it, as before.

## Upgrading to 20.6

No migration. The engine needs Ruby 3.3 or newer. The EmulatorJS binding takes `later_options`, core options set in the running core. The Plus/4 and C16
web players use it to keep their disk drive, so a program can load files as it runs.

## Upgrading to 20.5

No migration. The marker option `programs` takes up to 48 folders on `c64`, `plus4` and `c16` (4 before).

## Upgrading to 20.4

No migration. The marker option `programs` works with ACME and on `plus4` and `c16` too: each folder's
`main.asm` becomes a file of its own on the release disk (see *The `c64`, `plus4` and `c16` platforms*).

## Upgrading to 20.3

No migration. The Plus/4 and C16 Paint profile has packed pictures (`packed_hires`, `packed_multicolor`), with the
new encoder `ted_dictionary`: `WarpEngine::Platform` hosts that run `warpengine-paint` in CI need a CLI that knows it
(Toolbox 2.27 or newer) before a project uses the presets.

## Upgrading to 20.2

- Run the migration: it creates `role_assignments`. Nothing else changes for a host without
  an `access_control` block.
- To turn access control on, give your admins a role **before** the block goes live, in a
  migration for example: with it whoever has no role gets `default_role`. Declare your own admin
  pages with `resource` and run `rake warp_engine:access:check`.

## Upgrading to 20.0

A store link is recognised by its URL; the link has no fields for it any more.

- Add `external_stores` to the initializer with the base URLs of your stores (see *Stores
  elsewhere*), the address of the `indie2go` feed included. Without it no link is a store link.
- `SoftwareLink` has `store?` and `store_base_url`, worked out, in place of the `store` and
  `base_url` attributes; the Admin API no longer takes `store` and `baseUrl` for a link. What
  the catalog and the Admin API answer is unchanged, so `api` stays **15**.
- Run the migration: it drops `kind`, `storefront` and `track_updates` from `software_links`.
  A host that deploys without downtime goes to 19.0 first, as 18 still reads them. `store` and
  `base_url` stay, unused, until a later release.

## Upgrading to 19.0

A store link is a link with a flag and the store's address; the declared storefronts are gone.
Run the migration: it marks the store links and takes their base URL from their URL.

- Delete the `storefront` lines of the initializer (the setting no longer exists).
- `we.metadata.json` has no `storefronts`; a publish ignores the key. Set store pages in the
  admin or through the Admin API.
- `SoftwareLink` has `store` and `base_url` in place of `kind`, `storefront` and
  `track_updates`: every store link is on *Store Updates*. The three old columns stay in the
  table, unused, so that a host still running 18 beside 19 during a deploy keeps working; a
  later release drops them.
- The catalog's `api` is **15**: a link has `store` and `baseUrl` instead of `kind` and
  `storefront`, and the vocabulary has no `storefronts`. The Admin API's links and store updates
  changed the same way (`?storefront=` is `?baseUrl=`), and a store update has the link's `label`.
- The descriptor of the `indie2go` feed has no `storefront`.

## Upgrading to 18.4

18.4 adds products and store updates; run the migrations (two new columns on
`software_links`, one on `softwares`).

- The catalog's `api` is **14**: every entry has `product` (see *Products*), and
  `GET /api/software` and the facets take `product=`. A reader of api 13 that ignores unknown
  keys reads it unchanged.
- `storefront` takes `track_updates:` (default `false`); see *Stores elsewhere*. A
  `Storefronts::Storefront` built by hand needs the new `track_updates` member.

## Upgrading to 18.2

18.2 types the whole engine (see *Types (RBS)*); the behaviour is unchanged apart from
three fixes:

- A `file_container_path` given as a `Pathname` (as the initializer example does with
  `Rails.root.join`) no longer raises in the catalog serializers and the client config.
- `Platform::Builder#variant` keeps the builder's shared kinds when it refuses a variant
  declared twice.
- The value objects made with `Data.define`/`Struct.new` and a block are now classes
  (`class X < Data.define(...)`): same members, same construction. A host that reopened one
  with `X.class_eval` still can; one that compared `X.superclass` sees the anonymous class.

A host that type-checks with Steep gets the engine's signatures from `sig/` through
`rbs collection` (with the Rails gems of gem_rbs_collection); the old `steep/stubs`
stand-ins for the untyped engine are gone.

## Upgrading to 18.0

A store engine's listing rule is the initializer's alone: `client_rule :KEY, allow: [...],
deny: [...]` replaces the `allowed_tags` and `denied_tags` of `Clients::Config` (the *Store
Engines* page, the Admin API's `allowedTags` / `deniedTags`, `Config#rule`). Put the lists an
admin saved into the initializer before you run the migration, which removes both columns.

## Upgrading to 17.0

The audience rules are the initializer's alone (`audience :public, deny: [...]`): the
*Audiences* admin page, `Catalog::AudienceRule` (the `audience_rules` table),
`Catalog::AudienceService`, `Audiences.override`, `Audiences.source`, `Audiences.code_rule`
(`Audiences.rule` answers it) and the Admin API's `PATCH` and `DELETE /audiences/KEY` are gone;
an `Audience` of the Admin API is `key`, `allow` and `deny`. Run the migrations:
`audience_rules` is dropped, and a rule an admin saved there is lost; put it in the
initializer first if it differed from the code.

## Upgrading to 16.0

The publish mode of a publishing feed (`indie2go`) is the initializer's alone: the *Feeds* admin
page, the `feed_settings` table, `PublishingService#set_mode`, `Publishing#configured_publish_mode`
and the Admin API's `GET/PUT /feeds/KEY/settings` are gone. On upgrade:

- Run the migrations: `feed_settings` is dropped. A mode an admin saved there is lost; put it in
  the feed's block (`publish :manual`) if it differed from the configuration.
- Call `publish_mode` where `configured_publish_mode` was called; `Publishing::PUBLISH_MODES`
  replaces `FeedSetting::PUBLISH_MODES`.
- The WarpEngine menu is grouped (`WarpEngine::Admin::Menu`): a host page under
  `parent: "WarpEngine"` stays on the menu itself; move it into a group with
  `parent: WarpEngine::Admin::Menu.parent(:catalog)` (or `:platform`, `:feeds`, `:access`,
  `:system`). A host theme that styles only the first dropdown level needs a rule for the
  nested one.
- The software list has one *Tags* column (status and category among the tags) and one filter
  per tag: `q[tagged_KEY]=VALUE` (`none` for no value; the ransack scopes come from
  `Tags.scope_name`). A link to the old `q[taggings_value_key_eq]` filter no longer filters.
  The *Tags* page is one table.
- The Admin API has an `images` resource (the image library). A custom `image_adapter` gets it
  by adding `library`, `rename` and `delete` (the `_Library` interface); without them the
  resource is left out.

## Upgrading to 15.1

The `indie2go` feed follows the store's new upload API: a release goes with every target's ZIP
(`web`, and the release's `win_x64` and `linux_x64` ZIPs as `win64` and `linux64`), each to the
upload address the metadata call answers, a big one in chunks. The metadata's `release` has an
`artifacts` list (`target`, `size`, `sha256`) instead of one `size` and `sha256`, and
`platforms` lists the targets sent. The old `POST /warp-engine/artifact` call is gone. Nothing
to change in the host; `targets :web` keeps the feed to the web build alone. The publication's
`remote_status` is now the store's upload state (`waiting`, `in_review`, `published`).

## Upgrading to 15.0

The fediverse tables come from the `hailing_frequencies` gem (`~> 0.3`): the engine's own `ap_*`
tables, their models (`Follower`, `Reaction`, `RemoteActor`, `Delivery`, `BlockedDomain`) and its
`DeliveryJob` and `DeliveryService` are gone. `Feeds::ActivityPub::Actor`, `Note`, `RemoteFollow`
and `RemoteRelease` are now subclasses of the gem's `Actor`, `Item`, `Following` and `Inbound`, and
the rest are the gem's models, reached through the same repositories. On upgrade:

    bin/rails hailing_frequencies:install:migrations
    bin/rails db:migrate

A host that has not copied the gem's migrations gets them from the engine's migration paths. The
engine's migration `MoveActivityPubToHailingFrequencies` then moves every row of `ap_*` into `hf_*`
and drops the old tables: each actor and post keeps its address (`/ap/actors/:id`, `/ap/notes/:id`,
stored in `uri`), each key is opened with `Sync::SecretBox` and sealed again by the gem, delivery
statuses keep their words in the Admin API (`queued`, `succeeded`, `failed`, `skipped`), a delivery
still queued is kept as failed (send it again from the Admin API), the cached remote actors are
fetched again when needed. It stops before changing anything when a handle of the engine is already
taken on the same domain by an actor of the gem, or when the gem's 0.3 tables are missing; rename
one and run it again. It cannot be rolled back.

Deliveries and remote actor fetches now follow the gem's HTTP settings (`HailingFrequencies.configure
{ |c| c.user_agent = ...; c.allow_private_hosts = ... }`); the feed's `timeout` and
`allow_private_hosts` still apply to looking up another engine to follow.
The Admin API keeps its paths and fields; `ApplicationRecord::MODEL_NAMES` no longer lists the
ActivityPub models.

## Upgrading to 14.1

The engine now depends on the `hailing_frequencies` gem (`~> 0.2`): the HTTP Signatures and
the signed requests of the `activity_pub` feed come from it, unchanged. It is published in the
same registry as `warp_engine`, so a host that takes the engine from there needs no change;
only its `Gemfile.lock` gains the gem. Nothing is mounted or migrated: the engine loads only
`hailing_frequencies/signature` and `hailing_frequencies/http`.

## Upgrading to 14.0

The `indie2go` feed exists once per host, like `sync`, `forks` and `activity_pub`: its
settings move into the block of its `feed` line, which takes only `origins` besides (another
option fails the boot), and it declares its storefront itself:

```ruby
feed :indie2go, type: :indie2go do
  api_key          ENV["INDIE2GO_API_KEY"]
  allowed_tags     %w[publish_indie2go:true]
  ready_platforms  tic80: :runtime_bundle, phaser: :html
  picture_min_size 320, 180
  publish          :manual
end
```

- Delete `storefront:` (always `indie2go`) and the host's `storefront :indie2go` line, unless
  it should have another label or address.
- The JSON log lines of every pushing feed are `[warp_engine.TYPE]` with the events `call`
  and `delivery`: `indie2go`'s `partner_call` is `call`, `partner_delivery` is `delivery`.
  `sync`, `forks` and `activity_pub` write `delivery` lines too. Update the log queries.
- A feed's `capabilities` may hold `publishing` (`indie2go`'s are `pushing`, `publishing`).

## Upgrading to 13.0

The `partner_store` feed type is `indie2go` now (`WarpEngine::Feeds::Indie2go`): it is Indie
2 Go's, and the fields it asks for are the engine's, not the host's. In the initializer:

- `feed :indie2go, type: :partner_store` becomes `feed :indie2go, type: :indie2go`; the
  `base_url` may go (default `https://indie2go.com`), and an API key alone switches it on.
- Delete the `feed_schema` block and the feed's `schema:` option: `feed_schema` is gone from
  the configuration, and an unknown option fails the boot. Saved metadata stays (it is kept
  by feed key).
- The log lines are `[warp_engine.indie2go]` instead of `[warp_engine.partner_store]`.
- The feed's descriptor has no `schema` key.

## Upgrading to 12.7

Nothing to migrate. The software's admin page is in tabs on their own routes (Details,
Images, Links, Releases, one tab a host's `additional_resource` at
`/admin/softwares/:id/ASSOCIATION`, Feed metadata); the publish state and *Publish* are in
the *Publish To* sidebar. The `assembly64` and `activity_pub` feeds have a metadata schema of
their own, so their metadata is on the Feed metadata tab and the Admin API's
`/feeds/KEY/softwares/NAME/metadata` takes them; the directory name moved to that tab too.
The nested admin routes of releases and links (`/admin/softwares/:id/releases`, `/links`) are
the tabs now; the lists stay at `/admin/releases` and `/admin/links`.

## Upgrading to 12.5

Nothing to migrate. A `partner_store` feed takes `picture_min_size: [ width, height ]`.

## Upgrading to 12.5

Nothing to migrate. A `partner_store` feed takes `picture_min_size: [ width, height ]` and
logs its calls and sends as `[warp_engine.partner_store]` JSON lines (see *Stores elsewhere*).

## Upgrading to 12.4

Nothing to migrate. The feed panel of the software page lists the software's last
deliveries with the store's answer; a schema field takes `required_if:`.

## Upgrading to 12.3

Nothing to migrate. The *Feed Publish* and *Feed Metadata* admin pages are gone: a
publishing feed's state, *Publish*, the pending deliveries and the metadata form are a
panel on the software's admin page, and the publish mode is switched on the new *Feeds*
page. A `partner_store` feed now refuses a title its tag rule keeps out (12.2 sent it in
`auto` mode and held it in `manual` mode).

## Upgrading to 12.2

Run the migrations: `software_links` gets `kind` and `storefront`, `feed_deliveries` an
`event`, and `feed_settings`, `feed_publications`, `feed_software_metadata` are new.
Nothing changes until the host declares a storefront, a feed schema or a `partner_store`
feed (see *Stores elsewhere*).

- WECP `api` 13, additive: a software link has `kind` (`link` or `store`) and `storefront`;
  the vocabulary has `storefronts`.
- Publish metadata takes `storefronts` and `feeds`; the metadata JSON Schema lists them.
- A tag can be `internal: true`; `Catalog::Tags.own` leaves those out, `Catalog::Tags.internal`
  lists them.
- A feed delivery line can be `pending` (a manual publishing feed's held publish); the log's
  pruning never removes those.

## Upgrading to 12.0

`status` and `category` are named tags now, and visibility is an audience rule (see
*Named tags* and *Audiences*). Run the migration: it copies `softwares.status` and
`softwares.category` into `software_taggings`, turns the statuses whose `default_visible`
was off into an `audience_rules` override of `public` and `clients` (unless it was just
`development`, the engine's default), moves `client_configs.statuses` into
`allowed_tags` (`status:KEY`), and drops the two columns and the `software_statuses` and
`software_categories` tables.

- Removed: `Catalog::SoftwareStatus`, `Catalog::SoftwareCategory`, their repositories,
  admin pages, admin serializers and the Admin API's `software_statuses` and
  `software_categories` (the *Tags* and *Audiences* pages and `audiences` take their place).
  A category is a closed list: declare the ones you use (`tag :category do … end`), a value
  not declared is an orphan row that nothing serves (`rake warp_engine:tags:check`).
- `Software.where(status: …)` and `group(:category)` no longer work: use the scopes
  `with_statuses`, `with_category`, `with_tags`, `without_tags`
  (`Software.without_tags(status: %w[development])` in an access policy).
- Feed option `statuses` (directories, Atom, Assembly64) → `allowed_tags` /
  `denied_tags`; `Catalog::Selection.new(statuses:)` → `rule:`; `PublicRule#reason(release,
  listed:)` → `PublicRule.new(rule:).reason(release)`.
- Sync `allowed_/denied_statuses` and `allowed_/denied_categories` → `allowed_tags` /
  `denied_tags` (`status:released`, `category:game`); `allowed_tags` now needs one value of
  every tag it names (it took any one before), and `allowed_softwares` no longer pairs with
  the categories either-or: every list given must match.
- `Clients::Config#statuses` → `allowed_tags` / `denied_tags`.
- WECP `api` 12, additive: `/api/software` and `/facets` take `audience=`, `allow=` and
  `deny=`; the vocabulary has `audiences` and `badgeLabel` / `abbr` on statuses and
  categories, both lists empty on a catalog without the tag; a software's `status` /
  `category` is `null` there.

## Upgrading to 11.6

Run the migration (`software_taggings`). The catalog envelope's `api` is 11: a software has
`tags`, the vocabulary `tags`, the facets `tags`, and `/api/software` and `/facets` take
`tag[KEY]=`. The directory index is version 3 (`#SHELF 3`, a `tags` field at the end of
the line; a version 2 reader reads it as before). Nothing changes until the host declares
a tag (see *Named tags*).

## Upgrading to 11.5

Nothing to migrate. A new feed type, `rss`, serves Atom feeds of the releases and the new
software under `/api/feeds/KEY/` (see *Atom feeds*); add a `feed :KEY, type: :rss` line to
offer them.

## Upgrading to 11.4

Nothing to migrate. The catalog envelope's `api` is 10: a software's `fediverse` carries `followers`,
`likes` and `boosts`. `activity_pub { on_reply { |reply| ... } }` gets the replies to the posts (see
*ActivityPub*), which were dropped before and still are without it. The upload step of the generated
pipelines puts `RELEASE_NOTES.md` into the metadata's `notes` (the section of the version in a
changelog) and installs `jq` beside `curl` when it runs without a tools image.

## Upgrading to 11.3

Nothing to change. The C64 graphics profile has a new preset, *Bitmap set (multicolor)*
(`bitmap_set_multicolor`), with the `bitmap_set` export: multicolor bitmaps, one a frame, over
a shared base picture, written as the base and each frame's changed cells (WarpEngine
Toolbox 2.22+ writes it).

## Upgrading to 11.2

Nothing to change. The C64 graphics profile has a new preset, *Character screens
(multicolor)* (`screens_multicolor`), with the `screen_set` export: multicolor character
screens, one a frame, sharing a character set per band of rows, with their own background,
$D022 and $D023 per character row, stable or pinned character codes, and a color per
character or a color map per screen (WarpEngine Toolbox 2.20+ writes and imports it).

## Upgrading to 11.1

Nothing to change. More seams are typed in `sig/`: the catalog event and the delivery
log of a pushing feed, the Admin API authenticator and its `Principal`, the
`subject_resolver` and `WarpEngine::Local::Provider` (see *Types (RBS)*).
A host that type-checks its own adapters can declare them against these.

## Upgrading to 11.0

11.0 puts every feed type under `feeds/` (see *Modules and layers*): the sync, forks and
ActivityPub modules are now modules of their feed. The URLs, the route helpers, the tables,
the JSON, the Admin API and the models' param keys are unchanged; Ruby names are not.

1. **Drain the job queue first** (queued jobs carry the old class names), then deploy.
2. **Run the migrations.** `20261208090001_rename_warp_engine_11_types` rewrites the
   polymorphic type columns (`application_tokens.owner_type`, `softwares.owner_type`,
   `device_grants.subject_type`, `sync_peers.created_by_type`).
3. **Rename the constants:** `WarpEngine::Sync::X` → `WarpEngine::Feeds::Sync::X`,
   `WarpEngine::Forks::X` → `WarpEngine::Feeds::Forks::X`, `WarpEngine::ActivityPub::X` →
   `WarpEngine::Feeds::ActivityPub::X` (models, repositories, services, jobs, serializers,
   controllers, `Configuration`, `Transports` …). In `config/recurring.yml`:
   `WarpEngine::Sync::EventPruneJob` → `WarpEngine::Feeds::Sync::EventPruneJob`,
   `WarpEngine::ActivityPub::PruneJob` → `WarpEngine::Feeds::ActivityPub::PruneJob`,
   `WarpEngine::Forks::RecheckJob` → `WarpEngine::Feeds::Forks::RecheckJob`.
4. **The module helpers are class methods of the feed class now:** `WarpEngine::Sync.config`,
   `.outbound?`, `.inbound?` → `WarpEngine::Feeds::Sync.*`; `WarpEngine::Forks.config`,
   `.engine_url`, `.normalize_url`, `.own?`, `.public_url?`, `.announce?`,
   `.accept_announcements?`, `.denied?` → `WarpEngine::Feeds::Forks.*`;
   `WarpEngine::ActivityPub.config`, `.enabled?`, `.base_url`, `.domain`, `.actor_url` … and
   its constants (`CONTENT_TYPE`, `PUBLIC` …) → `WarpEngine::Feeds::ActivityPub.*`;
   `WarpEngine::Sync::SOURCES` → `WarpEngine::Feeds::Sync::SOURCES`,
   `WarpEngine::Forks::PRIVATE_RANGES` → `WarpEngine::Feeds::Forks::PRIVATE_RANGES`.
5. `WarpEngine::Feeds::Assembly64Controller` → `WarpEngine::Feeds::Assembly64::SearchController`;
   the shared feed code (`WarpEngine::Feeds::Base`, `Delivery`, `Inbound`, `FeedDelivery` …)
   keeps its names.
6. Host routes that point at a moved controller take its new path, e.g.
   `to: "activity_pub/actors#show"` → `to: "feeds/activity_pub/actors#show"`.

## Upgrading to 10.0

10.0 moves the engine into modules (see *Modules and layers*). The URLs, the route helpers,
the tables, the JSON, the Admin API (paths and OpenAPI schema names) and the models' param keys,
route keys and i18n keys (`WarpEngine::ApplicationRecord::MODEL_NAMES`) are unchanged; Ruby
names are not, and there are no aliases.

1. **Drain the job queue first.** Queued Solid Queue jobs carry the old class names and fail
   after the upgrade: stop enqueuing (or wait) until `solid_queue_ready_executions` and the
   scheduled ones are empty, then deploy.
2. **Run the migrations.** `20261207150001_rename_warp_engine_10_types` rewrites the polymorphic
   type columns that hold engine class names (`application_tokens.owner_type`,
   `softwares.owner_type`, `device_grants.subject_type`, `sync_peers.created_by_type`).
3. **Rename the job classes in `config/recurring.yml`**, e.g.
   `WarpEngine::DevReleasePruneJob` → `WarpEngine::Publish::DevReleasePruneJob`,
   `WarpEngine::SyncEventPruneJob` → `WarpEngine::Sync::EventPruneJob`,
   `WarpEngine::ActivityPubPruneJob` → `WarpEngine::ActivityPub::PruneJob`,
   `WarpEngine::FeedDeliveryPruneJob` → `WarpEngine::Feeds::DeliveryPruneJob`,
   `WarpEngine::SourceVerifyJob` → `WarpEngine::Catalog::SourceVerifyJob`,
   `WarpEngine::ForkRecheckJob` → `WarpEngine::Forks::RecheckJob`.
4. **Rename the constants the host uses** (`class_name:` strings included). The catalog's
   words moved under `WarpEngine::Catalog` (`WarpEngine::Software` → `WarpEngine::Catalog::Software`),
   `WarpEngine::Images` → `WarpEngine::Catalog::Images`, `WarpEngine::AccessPolicy` →
   `WarpEngine::Access::Policy`, `WarpEngine::CI` → `WarpEngine::Ci`. The load hook names
   (`:warp_engine_software` …) did not change.
5. **Model class methods that queried moved to repositories:**
   - `Catalog::SoftwareSource.for(software)` → `Catalog::SoftwareSourceRepository.for_software(software)`
   - `Catalog::SoftwareStatus.seed_defaults!`, `.ensured`, `.keys`, `.default_visible_keys` → `Catalog::SoftwareStatusRepository.*`
   - `Catalog::Software.statuses` → `Catalog::SoftwareStatusRepository.keys`
   - `Catalog::SoftwareCategory.register(key)` → `Catalog::SoftwareCategoryRepository.register(key)`
   - `Catalog::PlatformLink.for_platform(platform)` → `Catalog::PlatformLinkRepository.for_platform(platform)`
   - `Catalog::ReleaseAsset.for_relative_path(path)` → `Catalog::ReleaseAssetRepository.for_relative_path(path)`
   - `Catalog::Release.latest(releases, channel:)` → `Catalog::ReleaseChannel.latest(releases, channel:)`
   - `Access::ApplicationToken.authenticate(token, required_scope:)` → `Access::ApplicationTokenRepository.authenticate`
   - `Access::DeviceGrant.find_pending_by_user_code`, `.sweep_expired!` → `Access::DeviceGrantRepository.*`
   - `Ci::Repository.find_or_initialize_by_remote_repo_id(id)` → `Ci::CiRepositoryRepository.find_or_initialize_by_remote_repo_id(id)`
   - `Clients::Config.for(client)` (was `ClientConfig.for`) → `Clients::ConfigRepository.for_client(client)`
   - `Sync::Event.log(**attrs)` → `Sync::EventRepository.log`; `Sync::Event.release_attributes` → `Sync::EventRepository.log_release(release, **attrs)`
   - `Local::ProviderState.for(key)` → `Local::ProviderStateRepository.for(key)`

   Scopes stay on the models; `ApplicationToken.digest` and `DeviceGrant.normalize_user_code` too.
6. The presenters are gone: `WarpEngine::FileIcon` is `WarpEngine::Admin::Icons.file_svg`, the
   system information is `WarpEngine::Admin::SysInfoService`.
7. **Host routes that point at an engine controller** take its new path, e.g.
   `get "stores", to: "/warp_engine/api/stores#index"` → `to: "/warp_engine/clients/stores#index"`
   (the controllers are listed below).
8. Admin API: `GET /ci_repositories?active` with no value no longer filters (it returned nothing).

Every renamed constant:

**Models**

- `WarpEngine::ApActor` → `WarpEngine::ActivityPub::Actor`
- `WarpEngine::ApBlockedDomain` → `WarpEngine::ActivityPub::BlockedDomain`
- `WarpEngine::ApDelivery` → `WarpEngine::ActivityPub::Delivery`
- `WarpEngine::ApFollower` → `WarpEngine::ActivityPub::Follower`
- `WarpEngine::ApNote` → `WarpEngine::ActivityPub::Note`
- `WarpEngine::ApReaction` → `WarpEngine::ActivityPub::Reaction`
- `WarpEngine::ApRemoteActor` → `WarpEngine::ActivityPub::RemoteActor`
- `WarpEngine::ApRemoteFollow` → `WarpEngine::ActivityPub::RemoteFollow`
- `WarpEngine::ApRemoteRelease` → `WarpEngine::ActivityPub::RemoteRelease`
- `WarpEngine::ApplicationToken` → `WarpEngine::Access::ApplicationToken`
- `WarpEngine::CatalogEvent` → `WarpEngine::Catalog::Event`
- `WarpEngine::CiRepository` → `WarpEngine::Ci::Repository`
- `WarpEngine::ClientConfig` → `WarpEngine::Clients::Config`
- `WarpEngine::DeviceGrant` → `WarpEngine::Access::DeviceGrant`
- `WarpEngine::Download` → `WarpEngine::Catalog::Download`
- `WarpEngine::FeedDelivery` → `WarpEngine::Feeds::FeedDelivery`
- `WarpEngine::LocalProvider` → `WarpEngine::Local::ProviderState`
- `WarpEngine::LocalTask` → `WarpEngine::Local::Task`
- `WarpEngine::PlatformLink` → `WarpEngine::Catalog::PlatformLink`
- `WarpEngine::Release` → `WarpEngine::Catalog::Release`
- `WarpEngine::ReleaseAsset` → `WarpEngine::Catalog::ReleaseAsset`
- `WarpEngine::RuntimeComponent` → `WarpEngine::Platform::RuntimeComponent`
- `WarpEngine::RuntimeVersion` → `WarpEngine::Platform::RuntimeVersion`
- `WarpEngine::Software` → `WarpEngine::Catalog::Software`
- `WarpEngine::SoftwareCategory` → `WarpEngine::Catalog::SoftwareCategory`
- `WarpEngine::SoftwareFork` → `WarpEngine::Forks::SoftwareFork`
- `WarpEngine::SoftwareImage` → `WarpEngine::Catalog::SoftwareImage`
- `WarpEngine::SoftwareLink` → `WarpEngine::Catalog::SoftwareLink`
- `WarpEngine::SoftwareSource` → `WarpEngine::Catalog::SoftwareSource`
- `WarpEngine::SoftwareStatus` → `WarpEngine::Catalog::SoftwareStatus`
- `WarpEngine::SyncEvent` → `WarpEngine::Sync::Event`
- `WarpEngine::SyncPeer` → `WarpEngine::Sync::Peer`

**Controllers**

- `WarpEngine::Api::Admin::BaseController` → `WarpEngine::Admin::BaseController`
- `WarpEngine::Api::Admin::DocumentsController` → `WarpEngine::Admin::DocumentsController`
- `WarpEngine::Api::Admin::McpController` → `WarpEngine::Admin::McpController`
- `WarpEngine::Api::Admin::OperationsController` → `WarpEngine::Admin::OperationsController`
- `WarpEngine::Api::Auth::BaseController` → `WarpEngine::Access::BaseController`
- `WarpEngine::Api::Auth::DeviceTokensController` → `WarpEngine::Access::DeviceTokensController`
- `WarpEngine::Api::Auth::DevicesController` → `WarpEngine::Access::DevicesController`
- `WarpEngine::Api::Auth::TokensController` → `WarpEngine::Access::TokensController`
- `WarpEngine::Api::BuildsController` → `WarpEngine::Publish::BuildsController`
- `WarpEngine::Api::Ci::BaseController` → `WarpEngine::Ci::BaseController`
- `WarpEngine::Api::Ci::PipelineRunsController` → `WarpEngine::Ci::PipelineRunsController`
- `WarpEngine::Api::Ci::RepositoriesController` → `WarpEngine::Ci::RepositoriesController`
- `WarpEngine::Api::Clients::ConfigsController` → `WarpEngine::Clients::ConfigsController`
- `WarpEngine::Api::Clients::InstallersController` → `WarpEngine::Clients::InstallersController`
- `WarpEngine::Api::Clients::ReleasesController` → `WarpEngine::Clients::ReleasesController`
- `WarpEngine::Api::DownloadsController` → `WarpEngine::Catalog::DownloadsController`
- `WarpEngine::Api::ForksController` → `WarpEngine::Forks::ForksController`
- `WarpEngine::Api::RemoteReleasesController` → `WarpEngine::ActivityPub::RemoteReleasesController`
- `WarpEngine::Api::ServiceController` → `WarpEngine::Feeds::ServiceController`
- `WarpEngine::Api::SoftwareBuildsController` → `WarpEngine::Publish::SoftwareBuildsController`
- `WarpEngine::Api::SoftwareController` → `WarpEngine::Catalog::SoftwareController`
- `WarpEngine::Api::SoftwareFacetsController` → `WarpEngine::Catalog::SoftwareFacetsController`
- `WarpEngine::Api::SoftwareHighlightedController` → `WarpEngine::Catalog::SoftwareHighlightedController`
- `WarpEngine::Api::SoftwareVocabularyController` → `WarpEngine::Catalog::SoftwareVocabularyController`
- `WarpEngine::Api::StoresController` → `WarpEngine::Clients::StoresController`
- `WarpEngine::Build::ChecksController` → `WarpEngine::Publish::ChecksController`
- `WarpEngine::Build::ConfigsController` → `WarpEngine::Publish::ConfigsController`
- `WarpEngine::Build::ImagesController` → `WarpEngine::Publish::ImagesController`
- `WarpEngine::Build::PlatformsController` → `WarpEngine::Platform::PlatformsController`
- `WarpEngine::Build::PublishController` → `WarpEngine::Publish::PublishController`
- `WarpEngine::Build::RemovalsController` → `WarpEngine::Publish::RemovalsController`
- `WarpEngine::Build::RuntimesController` → `WarpEngine::Platform::RuntimesController`
- `WarpEngine::Build::UploadsController` → `WarpEngine::Publish::UploadsController`
- `WarpEngine::FilesController` → `WarpEngine::Catalog::FilesController`
- `WarpEngine::PlayController` → `WarpEngine::Platform::PlayController`
- `WarpEngine::WellKnownController` → `WarpEngine::Feeds::WellKnownController`

**Services**

- `WarpEngine::ActivityPubDeliveryService` → `WarpEngine::ActivityPub::DeliveryService`
- `WarpEngine::ActivityPubInboxService` → `WarpEngine::ActivityPub::InboxService`
- `WarpEngine::ActivityPubRemoteActorService` → `WarpEngine::ActivityPub::RemoteActorService`
- `WarpEngine::ActivityPubRemoteService` → `WarpEngine::ActivityPub::RemoteService`
- `WarpEngine::ActivityPubService` → `WarpEngine::ActivityPub::CatalogService`
- `WarpEngine::ApplicationTokenService` → `WarpEngine::Access::ApplicationTokenService`
- `WarpEngine::AssetCoverageService` → `WarpEngine::Publish::AssetCoverageService`
- `WarpEngine::BuildsService` → `WarpEngine::Publish::BuildsService`
- `WarpEngine::CiRepositoryService` → `WarpEngine::Ci::RepositoryService`
- `WarpEngine::CiRepositorySyncService` → `WarpEngine::Ci::RepositorySyncService`
- `WarpEngine::ClientConfigService` → `WarpEngine::Clients::ConfigService`
- `WarpEngine::DevReleaseService` → `WarpEngine::Publish::DevReleaseService`
- `WarpEngine::DeviceGrantService` → `WarpEngine::Access::DeviceGrantService`
- `WarpEngine::DisabledKindsService` → `WarpEngine::Catalog::DisabledKindsService`
- `WarpEngine::DownloadService` → `WarpEngine::Catalog::DownloadService`
- `WarpEngine::DownloadStatsService` → `WarpEngine::Catalog::DownloadStatsService`
- `WarpEngine::FileManagerService` → `WarpEngine::Admin::FileManagerService`
- `WarpEngine::FileService` → `WarpEngine::Catalog::FileService`
- `WarpEngine::ForkService` → `WarpEngine::Forks::ForkService`
- `WarpEngine::LocalCiService` → `WarpEngine::Local::CiService`
- `WarpEngine::LocalProviderService` → `WarpEngine::Local::ProviderService`
- `WarpEngine::PlatformDescriptionService` → `WarpEngine::Platform::DescriptionService`
- `WarpEngine::PlatformIntegrityService` → `WarpEngine::Platform::IntegrityService`
- `WarpEngine::PlayService` → `WarpEngine::Platform::PlayService`
- `WarpEngine::PublishCheckService` → `WarpEngine::Publish::CheckService`
- `WarpEngine::PublishService` → `WarpEngine::Publish::PublishService`
- `WarpEngine::ReleaseLayoutService` → `WarpEngine::Catalog::ReleaseLayoutService`
- `WarpEngine::RuntimeInstallService` → `WarpEngine::Platform::RuntimeInstallService`
- `WarpEngine::RuntimeMaintenanceService` → `WarpEngine::Platform::RuntimeMaintenanceService`
- `WarpEngine::RuntimeUploadService` → `WarpEngine::Platform::RuntimeUploadService`
- `WarpEngine::ScaffoldService` → `WarpEngine::Publish::ScaffoldService`
- `WarpEngine::SecretSyncService` → `WarpEngine::Ci::SecretSyncService`
- `WarpEngine::SoftwareHighlightedService` → `WarpEngine::Catalog::SoftwareHighlightedService`
- `WarpEngine::SoftwareService` → `WarpEngine::Catalog::SoftwareService`
- `WarpEngine::SourceVerifyService` → `WarpEngine::Catalog::SourceVerifyService`
- `WarpEngine::SyncImagesService` → `WarpEngine::Sync::ImagesService`
- `WarpEngine::SyncInboundService` → `WarpEngine::Sync::InboundService`
- `WarpEngine::SyncPeerService` → `WarpEngine::Sync::PeerService`
- `WarpEngine::SyncPushService` → `WarpEngine::Sync::PushService`
- `WarpEngine::SyncService` → `WarpEngine::Sync::SyncService`

**Serializers**

- `WarpEngine::Admin::ApActorSerializer` → `WarpEngine::ActivityPub::ActorAdminSerializer`
- `WarpEngine::Admin::ApBlockedDomainSerializer` → `WarpEngine::ActivityPub::BlockedDomainAdminSerializer`
- `WarpEngine::Admin::ApDeliverySerializer` → `WarpEngine::ActivityPub::DeliveryAdminSerializer`
- `WarpEngine::Admin::ApFollowerSerializer` → `WarpEngine::ActivityPub::FollowerAdminSerializer`
- `WarpEngine::Admin::ApNoteSerializer` → `WarpEngine::ActivityPub::NoteAdminSerializer`
- `WarpEngine::Admin::ApRemoteFollowSerializer` → `WarpEngine::ActivityPub::RemoteFollowAdminSerializer`
- `WarpEngine::Admin::ApRemoteReleaseSerializer` → `WarpEngine::ActivityPub::RemoteReleaseAdminSerializer`
- `WarpEngine::Admin::ApplicationTokenSerializer` → `WarpEngine::Access::ApplicationTokenAdminSerializer`
- `WarpEngine::Admin::CiRepositorySerializer` → `WarpEngine::Ci::RepositoryAdminSerializer`
- `WarpEngine::Admin::ClientConfigSerializer` → `WarpEngine::Clients::ConfigAdminSerializer`
- `WarpEngine::Admin::DeviceGrantSerializer` → `WarpEngine::Access::DeviceGrantAdminSerializer`
- `WarpEngine::Admin::DownloadSerializer` → `WarpEngine::Catalog::DownloadAdminSerializer`
- `WarpEngine::Admin::PlatformLinkSerializer` → `WarpEngine::Catalog::PlatformLinkAdminSerializer`
- `WarpEngine::Admin::ReleaseAssetSerializer` → `WarpEngine::Catalog::ReleaseAssetAdminSerializer`
- `WarpEngine::Admin::ReleaseSerializer` → `WarpEngine::Catalog::ReleaseAdminSerializer`
- `WarpEngine::Admin::RuntimeVersionSerializer` → `WarpEngine::Platform::RuntimeVersionAdminSerializer`
- `WarpEngine::Admin::SoftwareCategorySerializer` → `WarpEngine::Catalog::SoftwareCategoryAdminSerializer`
- `WarpEngine::Admin::SoftwareForkSerializer` → `WarpEngine::Forks::SoftwareForkAdminSerializer`
- `WarpEngine::Admin::SoftwareImageSerializer` → `WarpEngine::Catalog::SoftwareImageAdminSerializer`
- `WarpEngine::Admin::SoftwareLinkSerializer` → `WarpEngine::Catalog::SoftwareLinkAdminSerializer`
- `WarpEngine::Admin::SoftwareSerializer` → `WarpEngine::Catalog::SoftwareAdminSerializer`
- `WarpEngine::Admin::SoftwareSourceSerializer` → `WarpEngine::Catalog::SoftwareSourceAdminSerializer`
- `WarpEngine::Admin::SoftwareStatusSerializer` → `WarpEngine::Catalog::SoftwareStatusAdminSerializer`
- `WarpEngine::Admin::SyncEventSerializer` → `WarpEngine::Sync::EventAdminSerializer`
- `WarpEngine::Admin::SyncPeerSerializer` → `WarpEngine::Sync::PeerAdminSerializer`
- `WarpEngine::CiRepositorySerializer` → `WarpEngine::Ci::RepositorySerializer`
- `WarpEngine::DeviceGrantSerializer` → `WarpEngine::Access::DeviceGrantSerializer`
- `WarpEngine::PlatformLinkSerializer` → `WarpEngine::Catalog::PlatformLinkSerializer`
- `WarpEngine::ReleaseSerializer` → `WarpEngine::Catalog::ReleaseSerializer`
- `WarpEngine::SoftwareDetailSerializer` → `WarpEngine::Catalog::SoftwareDetailSerializer`
- `WarpEngine::SoftwareLinkSerializer` → `WarpEngine::Catalog::SoftwareLinkSerializer`
- `WarpEngine::SoftwareSerializer` → `WarpEngine::Catalog::SoftwareSerializer`

**Jobs**

- `WarpEngine::ActivityPubDeliveryJob` → `WarpEngine::ActivityPub::DeliveryJob`
- `WarpEngine::ActivityPubDispatchJob` → `WarpEngine::ActivityPub::DispatchJob`
- `WarpEngine::ActivityPubPruneJob` → `WarpEngine::ActivityPub::PruneJob`
- `WarpEngine::ActivityPubRemoteBackfillJob` → `WarpEngine::ActivityPub::RemoteBackfillJob`
- `WarpEngine::CiRepositorySyncJob` → `WarpEngine::Ci::RepositorySyncJob`
- `WarpEngine::DevReleasePruneJob` → `WarpEngine::Publish::DevReleasePruneJob`
- `WarpEngine::FeedDeliveryPruneJob` → `WarpEngine::Feeds::DeliveryPruneJob`
- `WarpEngine::FeedRefreshJob` → `WarpEngine::Feeds::RefreshJob`
- `WarpEngine::ForkAnnounceJob` → `WarpEngine::Forks::AnnounceJob`
- `WarpEngine::ForkRecheckJob` → `WarpEngine::Forks::RecheckJob`
- `WarpEngine::ForkVerifyJob` → `WarpEngine::Forks::VerifyJob`
- `WarpEngine::LocalTaskJob` → `WarpEngine::Local::TaskJob`
- `WarpEngine::PreviewCommentJob` → `WarpEngine::Ci::PreviewCommentJob`
- `WarpEngine::SourceVerifyJob` → `WarpEngine::Catalog::SourceVerifyJob`
- `WarpEngine::SyncBackfillJob` → `WarpEngine::Sync::BackfillJob`
- `WarpEngine::SyncEventPruneJob` → `WarpEngine::Sync::EventPruneJob`
- `WarpEngine::SyncImagesJob` → `WarpEngine::Sync::ImagesJob`
- `WarpEngine::SyncPushJob` → `WarpEngine::Sync::PushJob`
- `WarpEngine::SyncRemovalJob` → `WarpEngine::Sync::RemovalJob`

**Everything else**

- `WarpEngine::AccessPolicy` → `WarpEngine::Access::Policy`
- `WarpEngine::AccessPolicyGuard` → `WarpEngine::Access::PolicyGuard`
- `WarpEngine::AdditionalResource` → `WarpEngine::Feeds::AdditionalResource`
- `WarpEngine::AdminApi` → `WarpEngine::Admin::Api`
- `WarpEngine::AdminApi::Authenticator` → `WarpEngine::Admin::Api::Authenticator`
- `WarpEngine::AdminApi::Configuration` → `WarpEngine::Admin::Api::Configuration`
- `WarpEngine::AdminApi::Context` → `WarpEngine::Admin::Api::Context`
- `WarpEngine::AdminApi::Definitions::ActivityPub` → `WarpEngine::Admin::Api::Definitions::ActivityPub`
- `WarpEngine::AdminApi::Definitions::Catalog` → `WarpEngine::Admin::Api::Definitions::Catalog`
- `WarpEngine::AdminApi::Definitions::CiRepositories` → `WarpEngine::Admin::Api::Definitions::CiRepositories`
- `WarpEngine::AdminApi::Definitions::Feeds` → `WarpEngine::Admin::Api::Definitions::Feeds`
- `WarpEngine::AdminApi::Definitions::Files` → `WarpEngine::Admin::Api::Definitions::Files`
- `WarpEngine::AdminApi::Definitions::Local` → `WarpEngine::Admin::Api::Definitions::Local`
- `WarpEngine::AdminApi::Definitions::Meta` → `WarpEngine::Admin::Api::Definitions::Meta`
- `WarpEngine::AdminApi::Definitions::Runtimes` → `WarpEngine::Admin::Api::Definitions::Runtimes`
- `WarpEngine::AdminApi::Definitions::Schemas` → `WarpEngine::Admin::Api::Definitions::Schemas`
- `WarpEngine::AdminApi::Definitions::Statistics` → `WarpEngine::Admin::Api::Definitions::Statistics`
- `WarpEngine::AdminApi::Definitions::Sync` → `WarpEngine::Admin::Api::Definitions::Sync`
- `WarpEngine::AdminApi::Definitions::Tokens` → `WarpEngine::Admin::Api::Definitions::Tokens`
- `WarpEngine::AdminApi::Definitions::Vocabulary` → `WarpEngine::Admin::Api::Definitions::Vocabulary`
- `WarpEngine::AdminApi::DocsPage` → `WarpEngine::Admin::Api::DocsPage`
- `WarpEngine::AdminApi::Error` → `WarpEngine::Admin::Api::Error`
- `WarpEngine::AdminApi::Mcp` → `WarpEngine::Admin::Api::Mcp`
- `WarpEngine::AdminApi::OpenApi` → `WarpEngine::Admin::Api::OpenApi`
- `WarpEngine::AdminApi::Operation` → `WarpEngine::Admin::Api::Operation`
- `WarpEngine::AdminApi::Principal` → `WarpEngine::Admin::Api::Principal`
- `WarpEngine::AdminApi::RateLimiter` → `WarpEngine::Admin::Api::RateLimiter`
- `WarpEngine::AdminApi::Registry` → `WarpEngine::Admin::Api::Registry`
- `WarpEngine::AdminApi::Resource` → `WarpEngine::Admin::Api::Resource`
- `WarpEngine::AdminApi::Result` → `WarpEngine::Admin::Api::Result`
- `WarpEngine::AdminApi::Runner` → `WarpEngine::Admin::Api::Runner`
- `WarpEngine::AdminApi::Schema` → `WarpEngine::Admin::Api::Schema`
- `WarpEngine::AdminApi::Scopes` → `WarpEngine::Admin::Api::Scopes`
- `WarpEngine::AdminIcons` → `WarpEngine::Admin::Icons`
- `WarpEngine::ApiReference` → `WarpEngine::Admin::ApiReference`
- `WarpEngine::AssetCoverageChecklist` → `WarpEngine::Publish::AssetCoverageReport`
- `WarpEngine::CatalogFilters` → `WarpEngine::Catalog::CatalogFilters`
- `WarpEngine::ClientConfigUrls` → `WarpEngine::Clients::ConfigUrls`
- `WarpEngine::FeedRefreshing` → `WarpEngine::Feeds::FeedRefreshing`
- `WarpEngine::FileIcon` → WarpEngine::Admin::Icons (`file_svg`, `for_file`)
- `WarpEngine::FileResultDto` → `WarpEngine::Catalog::FileResultDto`
- `WarpEngine::Images` → `WarpEngine::Catalog::Images`
- `WarpEngine::Platforms::Builds` → `WarpEngine::Publish::PlatformBuilds`
- `WarpEngine::Platforms::MissingAssetsError` → `WarpEngine::Publish::MissingAssetsError`
- `WarpEngine::Platforms::Updatable` → `WarpEngine::Publish::Updatable`
- `WarpEngine::PublishInputDto` → `WarpEngine::Publish::PublishInputDto`
- `WarpEngine::ReleaseChannel` → `WarpEngine::Catalog::ReleaseChannel`
- `WarpEngine::ReleaseLayout` → `WarpEngine::Catalog::ReleaseLayout`
- `WarpEngine::RemovalNotifying` → `WarpEngine::Feeds::RemovalNotifying`
- `WarpEngine::Runtime` → `WarpEngine::Platform::Runtime`
- `WarpEngine::Runtime::Controls` → `WarpEngine::Platform::Runtime::Controls`
- `WarpEngine::Runtime::Definition` → `WarpEngine::Platform::Runtime::Definition`
- `WarpEngine::Runtime::Template` → `WarpEngine::Platform::Runtime::Template`
- `WarpEngine::Scm` → `WarpEngine::Ci::Scm`
- `WarpEngine::Scm::Gitea` → `WarpEngine::Ci::Scm::Gitea`
- `WarpEngine::SoftwareResponseBuilder` → `WarpEngine::Catalog::SoftwareResponseBuilder`
- `WarpEngine::StoreRegistry` → `WarpEngine::Clients::StoreRegistry`
- `WarpEngine::SubjectAuthentication` → `WarpEngine::Access::SubjectAuthentication`
- `WarpEngine::SyncRunnerForm` → `WarpEngine::Sync::RunnerForm`
- `WarpEngine::SysInfo` → `WarpEngine::Admin::SysInfoService`
- `WarpEngine::UpdateAuthentication` → `WarpEngine::Access::UpdateAuthentication`
- `WarpEngine::UploadInputDto` → `WarpEngine::Publish::UploadInputDto`

## Upgrading to 9.14

Run the migrations: `warp_engine_feed_deliveries` is new. Every pushing feed now has a delivery log the
Admin API reads and retries the same way, whatever table holds it: `GET /feeds/:key/deliveries` and
`POST /feeds/:key/deliveries/:id/retry`. Sync keeps `warp_engine_sync_events`, ActivityPub keeps
`warp_engine_ap_deliveries`; fork announcements and new feeds write `warp_engine_feed_deliveries`. Rows
older than 30 days go with `WarpEngine::Feeds::DeliveryPruneJob` (schedule it daily on the host).

Every receiving feed shares one blocked list and one rate limit (`WarpEngine::Feeds::Inbound`): the
host's `blocked_domains "spam.example"` line, the ActivityPub block list and the `/blocked_domains`
records of the Admin API. A blocked domain's fork announcements are dropped like a denied engine's.

## Upgrading to 9.13

Nothing to migrate. Every public feed holds one rule now, `WarpEngine::Catalog::PublicRule`: a
development build never goes out, and neither does a removed title, a title whose status the clients
do not list by default, or one the access policy hides or gates. A fork is therefore announced only
from a release that passes it, and a gated title gets no fediverse actor. The trusted sync feed is not
under the rule. `Catalog::Selection#reason`/`#admits?` give the same decision release by release.

## Upgrading to 9.12

Nothing to migrate. The catalog envelope's `api` is 9: in `GET /api/service` every feed carries
`audience`, `capabilities` (a subset of `static`, `dynamic`, `pushing`, `receiving`) and `version` (its
own contract's version), and the list now holds the public feeds only, the fork links (`forks`) and,
while it is on, the fediverse (`activity_pub`) among them; the trusted `sync` feed is listed only in the
Admin API. Sync, forks and ActivityPub are feeds now (`WarpEngine::Feeds::Sync`, `Feeds::Forks`,
`Feeds::ActivityPub`) and every catalog notification reaches them through one dispatcher
(`WarpEngine::Catalog::Event`, `WarpEngine::Feeds.dispatch`). Write their settings as feed lines:

    feed :sync, type: :sync do ... end                  # was: sync do ... end
    feed :forks, type: :forks do ... end                # was: forks do ... end
    feed :activity_pub, type: :activity_pub do ... end  # was: activity_pub do ... end

The old blocks still work and log a deprecation at boot; 10.0 removes them. A feed line may set
`origins:` (which origins of a published release the feed reacts to: `ci`, `sync`, `remote`); the
defaults keep today's behaviour (sync `ci`, forks and ActivityPub `ci` and `sync`). The fork endpoints
are drawn by the forks feed at the same paths.

The electron pipeline's `entry: tsc` step resolves the `@/` imports again: its pattern lost two
backslashes on the way through Woodpecker and stopped the build with a SyntaxError.

## Upgrading to 9.11.2

Nothing to migrate. 9.11.0 and 9.11.1 were tagged without the post controller (`/ap/notes/:id`) and never
published; take 9.11.2, and read the notes of both below.

## Upgrading to 9.11.1

Nothing to migrate. Route `/.well-known/nodeinfo` to the engine as well: it answers NodeInfo 2.1 while
ActivityPub is on.

## Upgrading to 9.11

Run the migrations (`bin/rails warp_engine:install:migrations db:migrate`): releases get `notes`, and
the `ap_*` tables of ActivityPub are created. ActivityPub stays off until `activity_pub { enabled true }`
(see *ActivityPub*); when turning it on, route `/.well-known/webfinger` and `/ap/` to the engine, schedule
`WarpEngine::ActivityPub::PruneJob` daily, and run `warp_engine:activity_pub:backfill` once. The catalog
envelope's `api` is 8: a software has `fediverse`, a release `notes`. A metadata file may carry `notes`.
`GET /api/remote_releases` is new.

## Upgrading to 9.10.1

Nothing to migrate. A platform file may name alternatives (`file %w[SOURCE/.clang-format SOURCE/lib/.clang-format]`),
listed in the description's `alternatives`; the DOS code style file is found where `dos-check` looks for it.

## Upgrading to 9.10

Nothing to migrate. A platform may name the files of its projects (`file "main.asm", why: "…"`, see *Platforms
of your own*), and its description lists them in `files`; the builtin platforms name theirs. The WarpEngine Toolbox
2.15 and later check a project against them on the Dashboard's Files tab.

## Upgrading to 9.9

Nothing to migrate. The pipelines' `paint` step also checks the project's `we.*.json` files against their schemas
(`warpengine-paint validate`, before `check`) when the Paint command line it downloads has that command (WarpEngine
Toolbox 2.9 and later); an older one is run as before. Point the CI adapter's `paint cli:` at a 2.9 release to have it.

## Upgrading to 9.8

Nothing to migrate on the host. A repository's software descriptor is now `we.metadata.json`: the
pipelines read it first, and fall back to `metadata.json` with a warning in the `version` step
(`WARNING: rename metadata.json to we.metadata.json`). Rename it in each repository
(`git mv metadata.json we.metadata.json`) without changing its version. The platform description
(`GET /build/platforms`) names `we.metadata.json` as the `json` metadata file. The uploaded file
keeps its name, `<name>-<version>.metadata.json`, so the stored releases stay as they are.

## Upgrading to 9.7

Nothing to migrate. A new builtin platform, `c16` (the Commodore 16): a package (`.prg` or
`.d64`), docs and the native players like `plus4`, ACME only, the `plus4` graphics profile, and on the
web the `vice_xplus4` core set to the C16. Give it a builder (the `plus4` one does) and an exporter
in the CI adapter, like `plus4`. The `commodore-pack` of the exporter image must know `c16`
(`build/c64-tools` player); the `plus4` players it writes now set yapeSDL's RAM back to 64 KB.
The Batocera and RetroArch store templates carry `c16` beside `plus4` (in `cplus4`, on the
`vice_xplus4` core in its default Plus/4 model).

## Upgrading to 9.6

Nothing to migrate. To check the games' graphics in CI, name the Paint command line in the CI adapter:
`paint cli: "<url of warpengine-paint.cjs>"` (WarpEngine Toolbox 2.7 or later, attached to its releases). Every
pipeline of a platform with a graphics profile then gets a `paint` step; without the setting nothing changes.

## Upgrading to 9.4

Nothing to migrate. WarpEngine Paint is on for `plus4` (the `plus4` profile: Colodore and YAPE TED palettes,
hires and multicolor character sets and bitmaps) and `dos` (the `dos` profile: the VGA mode 13h palette, 16×16 and
32×32 sprites and the 320×200 screen at a 5:6 pixel ratio).

## Upgrading to 9.3

Nothing to migrate. The `tic80` profile gains a 240×136 `background` preset exported as tiles and a map
(`encoder: :tilemap`), the `c64` profile a 320×200 `background_chars` preset exported as a character set,
a screen and a color map.

## Upgrading to 9.2

Nothing to migrate. The `modern` graphics profile turns WarpEngine Paint on for `phaser`, `electron`,
`ebitengine`, `godot` and `love`: an editable palette, 16/32/64 presets and any size up to 2048×2048,
exported as a sprite sheet with the engine's animation data (`meta`).

## Upgrading to 9.1

Nothing to migrate. Platform descriptions (`GET /build/platforms`) gain `graphics`: the
WarpEngine Paint profile of the platform, `null` where Paint is off. The builtin `tic80` and
`c64` have one; a host platform gets one with `graphics :<profile>` in its `register_platform`
block (see *Graphics profiles*).

## Upgrading to 9.0

One builtin platform is gone from `WarpEngine::Platform::BUILTIN`. Before deploying, remove the
softwares and platform links on a platform the engine no longer has, and drop its `platform`
entry from the CI adapter's configuration. `rake warp_engine:platforms:check` lists the rest.

## Upgrading to 8.1

Nothing to migrate. A marker option has a `label` and a `group` (`build`, `check`,
`release`): `option` takes `label:` (the key when missing) and `group:` (`build` when
missing), and the platform description lists both for every option, the common
`release`, `app` and `disable` too. `rake warp_engine:platforms:check` reports an
unknown group.

## Upgrading to 8.0

The served pipelines run only the engine's own commands. A repository's marker says the
platform and picks among the values the platform declares; nothing of the repository runs
as a step:

- the repository's other CI configs (`.woodpecker/*.yaml` next to the marker) no longer
  run: move a server deploy or any workflow of its own elsewhere;
- a marker with a key the platform does not take, or a value it does not allow, is refused
  (`422` with `problems`, `Ci::InvalidMarker`) instead of being dropped;
- the `check` step no longer runs `make check`: it runs only what the marker turns on
  (`format`, `test`, `lint`, `typecheck`, see *Pipeline configs*), and without one there is
  no check step. A template lists its check commands under `check`; `check: false` is gone;
- npm packages are installed with `--ignore-scripts`; electron runs no `npm run` script
  (`entry: tsc` builds a TypeScript app) and packages without the app's electron-builder
  hooks; phaser builds a bundled project only with `bundler: vite`;
- the store engines are checked and packed by the template (`scripts/ci-test.sh` and
  `scripts/pack.sh` are no longer run);
- `dos` builds by the source conventions of the `build/dos-tools` image (`programs`,
  `format`, `test`); `SOURCE/build.sh` and the test scripts no longer run in the CI;
- the c64 tests follow the layout (`test/*_test.c`, `test/*_sim.c`, `test: host|all`).

`option` takes `pattern:` and `list:` for a key that takes names; `MarkerOption` has
`pattern` and `list`, and the platform description lists them.

## Upgrading to 7.0

The `c64` and `plus4` pipelines no longer run the repository's Makefile: the
`build: make` marker option is gone, and a marker that still says it builds with
ACME. Pick the toolchain instead (`build: acme|oscar64|cc65`, with `optimize`,
`outline` and `net: ip65`, see *The `c64` and `plus4` platforms*). Code that
only runs on the development machine moves to a `host/` folder under `src/`.
`media: d64` needs no Makefile either: the pipeline writes the disk with `cc1541`.
The builder images need `cc1541` (both) and, for `net: ip65`, ip65 in
`/usr/local/share/ip65`.

## Upgrading to 6.2

The catalog envelope is `api: 7`: every entry of a release's `players` has `controls`
(see *Controls help*). Nothing else changes; a reader that ignores the field reads on.
A host's own runtime may add `controls { |params| ... }`, a binding `controls:`.

## Upgrading to 6.0

6.0 renames the engine to plain, common words (Redmine #666). Run `bin/rails db:migrate`: three
migrations rename the tables and columns, split `external_links` into `software_links` and
`software_sources` (the `kind = 'source'` rows become sources), and rewrite the stored values
(asset kind `cartridge` → `package` in `release_assets.kind` and `softwares.disabled_kinds`,
local role `forge` → `scm`). They run on MySQL and SQLite.

The renamed constants, with no aliases left behind:

| Old | New |
| --- | --- |
| `Outlets`, `Outlets::Base`, `::Wecp`, `::Assembly64` | `Feeds`, `Feeds::Base`, `::Wecp`, `::Assembly64` |
| `Outlets::Shelf` (+ `Builder`, `IndexFile`, `Layouts`, `Preview`) | `Feeds::Directory` (+ the same) |
| `Outlets::Materialized`, `Outlets::Served` (`materialized?`, `served?`) | `Feeds::Static`, `Feeds::Dynamic` (`static?`, `dynamic?`) |
| `Platform::DosShelfFolder` | `Platform::DosFolder` |
| `OutletRefreshJob`, `OutletRefreshing` | `FeedRefreshJob`, `FeedRefreshing` |
| `Catalog::Offer` (a feed's `offer`) | `Catalog::Selection` (a feed's `selection`) |
| `ExternalLink` (`Software#external_links`, `#source_link`) | `SoftwareLink` (`Software#links`) and `SoftwareSource` (`Software#source`) |
| `ForkLink` (`child_engine`, `child_name`, `child_title`; `Software#fork_links`) | `SoftwareFork` (`engine_url`, `name`, `title`; `Software#forks`) |
| `StoreClient`, `StoreClientService`, `StoreClientUrls`, `StoreClients` | `ClientConfig`, `ClientConfigService`, `ClientConfigUrls`, `Clients` |
| `Pipeline`, `PipelineService`, `PipelineSyncService`, `PipelineSyncJob` (`Software#pipeline`) | `CiRepository`, `CiRepositoryService`, `CiRepositorySyncService`, `CiRepositorySyncJob` (`Software#ci_repository`) |
| `LocalComponent`, `Local::Component(s)`, `LocalComponentService` | `LocalProvider`, `Local::Provider(s)`, `LocalProviderService` |
| `LocalOperation`, `LocalOperationJob` | `LocalTask`, `LocalTaskJob` |
| `Channels` (`Channels.for`) | `ReleaseChannel` (`ReleaseChannel.of`) |
| `Forge`, `Forge::Gitea`, `Forge::Null`, `Forge::Repo` | `Scm`, `Scm::Gitea`, `Scm::Null`, `Scm::Repo` |

`PipelineConfig` and the pipeline runs keep their names: they are about the runs.
A CI adapter of the host's own renames `activate_forge_repo(forge_repo_id)` to
`activate_scm_repo(scm_repo_id)` (see `sig/warp_engine/ci.rbs`).

The initializer changes with them:

| Old | New |
| --- | --- |
| `shelf :c64, kind: "cartridge", path: "shelves/C64"` | `directory :c64, kind: "package", path: "directories/C64"` |
| `outlet :x, type: :shelf` / `type: :assembly64` | `feed :x, type: :directory` / `type: :assembly64` |
| `register_outlet_type` | `register_feed_type` |
| `forge :gitea, ...` | `scm :gitea, ...` |
| `local_components do ... forge_port ... end` | `local_providers do ... scm_port ... end` |
| CI platform option `forge_release: true` | `scm_release: true` |
| platform DSL `shelf_folder`, `kind :cartridge` | `directory_folder`, `kind :package` |
| `config.outlets`, `config.outlet_types`, `config.forge_settings` | `config.feeds`, `config.feed_types`, `config.scm_settings` |
| rake `warp_engine:outlets:check`/`:sync` | `warp_engine:feeds:check`/`:sync` |

Move the folders of the directory feeds with the `path`: `shelves/<X>` → `directories/<X>`.
The CI scripts are `scripts/scm.sh` with the functions `scm_tag_lookup`, `scm_tag_delete` and
`scm_tag_create`; the generated pipelines pick them up by themselves. The notification
`warp_engine.fork_announced` carries `software_fork`, `warp_engine.scaffold` carries
`ci_repository`. The columns `softwares.shelf_name` and `downloads.outlet` are
`directory_name` and `feed`.

On the wire (`API_VERSION` 6):

- the asset kind `cartridge` is `package` everywhere the engine answers (the release assets,
  `disabledKinds`, `/api/stores/<client>/config.json`, `/api/builds`, the facets and the
  vocabulary); a release also has `packagePath` beside the old `cartridgePath`. The old name
  is still read wherever a kind comes in (the CI upload and publish, a sync peer, the Admin API
  bodies, the config and platform DSL), through `WarpEngine::AssetKinds.canonical`;
- a software's `externalLinks` is `links` (label and URL only); its `source` keeps its shape;
- the metadata key `shelf_name` is `directory_name`; the old key is still read (the publish
  check warns about it, the metadata schema marks it deprecated);
- `/api/service` lists the feeds under `feeds`;
- `/api/ci/pipelines` is `/api/ci/repositories` (`/:id/status`, `POST /:id/trigger`); the fields
  stay;
- the Admin API is version 2 under `/api/admin/v2`: `/ci_repositories`, `/feeds`,
  `/softwares/:softwareId/links` and `/links/:id`, `GET/PUT/DELETE /softwares/:softwareId/source`,
  `/forks`, `/client_configs`, `/local_providers`, `/local_tasks/:id`; the include
  `externalLinks` is `links`, a fork has `engineUrl`/`name`/`title`, a download `feed`, a feed
  `static`/`dynamic` and its check `selection`, the scaffold and local CI results
  `ciRepositoryId`. The MCP tools follow the resource names (`ci_repository_list`,
  `feed_check`, `source_set` …).

The `INDEX.TXT` header keeps its `#SHELF` token: the clients read it.

## Upgrading to 5.10

Nothing to migrate. Every generated pipeline changes in ways a repo may notice:

- a `check` step runs `make check` in the builder image where the Makefile has that
  target — a repo whose `check` target needs more than the builder image has must fix
  it or rename it;
- native targets are packed by the shared `warp_target`: each zip now has the repo's
  `LICENSE` and `README` (tic80, LÖVE and electron had none), the golang cli zips'
  root folder ends in `-cli`, and a target whose kind is neither required nor
  optional fails the build when it does not compile;
- electron's `win_x64` is optional, and its two steps are one, `binaries`;
- the c64/plus4 native players are built on every push, not only on tags; only the
  `dos` and store-engine `package` steps (`release: true`) wait for the tag;
- every step on the builder or exporter image pulls it;
- a `web_shell` that cannot be downloaded fails the build instead of packing an error
  page; ebitengine generates an `index.html` where the repo has none;
- `web.enabled: false` keeps a release off the web even when it has an `html` folder.

A template of the host's own gets `targets` and may use `warp_target`, `release: true`
and `check: false`; a platform may declare its marker `option`s. The metadata schema
wants an SPDX `license`. The Admin API's scaffold takes `app`.

## Upgrading to 5.9

A new migration adds `softwares.app` (run `bin/rails db:migrate`). The catalog envelope is
`api: 4`: an asset of a download-only kind carries `"launch": false`; a client that starts
whatever it installs should check it. The new `golang` platform needs an entry under the CI
adapter's `platforms:` with a Go builder image (cgo headers for the `gui` variant). A host CI
adapter of its own gets `built_kinds(platform, app:)` with an `app` for a platform with
variants, and a platform description has `apps`.

## Upgrading to 5.8

The `c64` and `plus4` platforms take a `.d64` as the `cartridge` beside the `.prg`
(marker option `media: d64`). Nothing changes for a PRG release. Give the C64
builder image a disk tool (`c1541`) and the exporter a `commodore-pack` that
accepts a `.d64`. A store client that filters the C64 or Plus/4 cartridge by
`ext: ".prg"` misses disk releases: set its `ext` to `""` on the *Store Engines*
page. A platform description's kinds carry `uploads` beside `upload`.

## Upgrading to 5.7

Run the new migration (the `store_clients` table). The `batocera` and
`retroarch` platforms are new: give them a builder with `python3`, `shellcheck`,
`curl` and `tar` in the host's `ci` block. The `warp_engine:store` generator is
gone: the engine serves the store engines itself under `/api/stores/<client>/`
(see *Store engines*); delete the `public/stores/batocera` and
`public/stores/retroarch` files it wrote, and set what they said on the *Store
Engines* admin page.

## Upgrading to 5.6

Run the new migration (`external_links.kind`, `ref`, the source check columns;
the fork columns of `softwares`; the `fork_links` table). It turns every kept
`Repository` link into the software's `source`. The catalog envelope is `api: 3`
(new `software` fields `source`, `forksAllowed`, `forkOf`, `forksCount`, and
`kind`, `ref`, `public` on external links). Everything else is off until you
add a `forks` block; schedule `SourceVerifyJob` and `ForkRecheckJob` (see *Forks*).

## Upgrading to 5.5.1

The local CI's git remote is `wplocal` (`remoteName` of `POST /softwares/:id/local_ci`), no longer `warp`.

## Upgrading to 5.5

Nothing to change: `local_components { name_prefix }` and the `warp_engine:local:*` tasks are new.

## Upgrading to 5.4

Run the migration (`local_components`, `local_operations`). Nothing changes until a host turns
`local_components { enable }` on; a server host leaves it off.

## Upgrading to 5.3

Run the migration (`sync_peers.allowed_channels`, `created_by`; `software_images.origin`).
Nothing else changes until you turn something on: peers keep the global channels, pairing
stays with the administrators (`inbound { pairing :anyone }` opens it), and a host whose
image adapter keeps files (`Images::HostModel`, the default) sends galleries with its
releases. `sync:pair` is a new Admin API scope; a host authenticator that maps its own
scopes may grant it.

## Upgrading to 5.2

Nothing to change: `profile`, `sync_target` and `/.well-known/warp-engine` are new, and the
migrations run on SQLite too (one data migration of 5.0 lost its MySQL-only `UPDATE … JOIN`).

## Upgrading to 5.1

Nothing to change in a host. New: the `rsync` sync transport; a peer that uses it needs
`rsync` and `ssh` in the host's image.

## Upgrading to 5.0

Sync has two directions and its partners are peers.

- Run the migrations: `sync_servers` becomes `sync_peers` (the `host` moves into
  `transport_options`, `active` becomes `outbound_enabled`), `sync_events` gets
  `sync_peer_id` (was `sync_server_id`) and `software_id` (filled in by name), `releases`
  get `origin` (`ci` for every existing one) and `sync_peer_id`.
- The initializer: the sync settings move into `outbound do … end`; naming one in the
  `sync` block raises with where it went.

  ```ruby
  feed :sync, type: :sync do
    outbound do
      enabled true
      allowed_platforms %w[c64]
    end
  end
  ```

- A receiving engine now has to switch inbound on (`sync { inbound { enabled true } }`),
  and a `sync` token must belong to a peer: create a peer for each engine that pushes
  here (outbound off if you do not push back), issue its inbound token and give it to that
  engine. Older `sync` tokens owned by other records are refused (403). Releases that came
  by sync before 5.0 have `origin` `ci`; mark them `sync` if `protect_local` should not
  guard them.
- Renamed: `WarpEngine::SyncServer` → `WarpEngine::Sync::Peer`, the admin *Sync Servers* →
  *Sync Peers*, Admin API `sync_servers` → `sync_peers` (`serverIds` → `peerIds`, `servers`
  → `peers`), rake `ALL_SERVERS` → `ALL_PEERS`, `Sync::Client` → `Sync::Transports::Http`,
  `Sync::ConnectionError` → `Sync::Transport::Unreachable`, `Sync.enabled?` →
  `Sync.outbound?` / `Sync.inbound?`. No aliases.
- The `warp_engine.publish` payload carries `peer`.

## Upgrading to 4.8

Nothing to change in a host. New: the Admin API reference on SysInfo, links in the
SysInfo nodes, and the `public_docs_url` setting of the `admin_api` block.

## Upgrading to 4.7

Nothing to change in a host. A manual sync run (the runner, the server page's
buttons, `POST /sync_servers/:id/push`, `POST /sync_servers/run`, `rake
warp_engine:sync:push`) now leaves out what the other server already has; send them
again with *Skip what the server already has* unticked, `skipExisting: false` or
`FORCE=1`.

## Upgrading to 4.6

Nothing to change in a host. New: the Sync Runner admin page, *Full sync* on a sync
server's page, `POST /sync_servers/run` and the run options of
`POST /sync_servers/:id/push` and `rake warp_engine:sync:push` (see *Sync*).
`SyncService#backfill` now answers a `RunResult` (`queued` is a count, `releases`
the releases).

## Upgrading to 4.5

- Run the migrations: they add the `sync_servers` and `sync_events` tables and
  `softwares.sync_enabled`. Sync stays off until the initializer turns it on (see
  *Sync*).
- New token scope `sync`. A token holding it is made `unrestricted` on save and is
  not written to any pipeline secret; in the Admin API only an unrestricted caller
  can issue one.
- The `warp_engine.publish` payload carries `source` (`:ci` or `:sync`), and
  `PublishService#publish` takes a `source:` keyword (default `:ci`).
- To prune the sync log, schedule `WarpEngine::Sync::EventPruneJob`.

## Upgrading to 4.1.6

The TIC-80 pipeline's `binaries` step embeds the cart with `tic80-export` instead of
TIC-80's `export win|linux|mac`, which fetches its players from tic80.com and fails
since tic80.com serves the 1.1 players only. A host's `tic80` builder must have
`tic80-export`: `git.teletypegames.org/build/tic80pro:latest` or `:2026.11.17.3` and
later (the example stack moves to the image set `2026.11.17.3`).

## Upgrading to 4.1.5

Nothing to change in a host. The example stack moves to the image set `2026.11.17.2`: its `dos-builder` fills in a missing `dos` block from the software name, so a DOS project from the toolbox's template builds and releases.

## Upgrading to 4.1.4

Nothing to change in a host. New: `rails g warp_engine:store batocera|retroarch` writes a store config and installer for the host's catalog into `public/stores/`.

## Upgrading to 4.1.3

Nothing to change in a host. The example stack gets a catalog page at `/` (`CatalogController`, two plain views over the same data `/api/software` serves); the admin stays at `/admin`.

## Upgrading to 4.1.2

Nothing to change in a host. The example stack pins its builder images to the dated tag `2026.11.17` instead of `latest`.

## Upgrading to 4.1

- New: `WarpEngine::Publish::DevReleasePruneJob` and the `dev_release_ttl_days` and
  `dev_release_keep_branches` settings. The job is not scheduled by the engine; nothing changes
  until the host runs it.

## Upgrading to 4.0

- Migration: `releases.channel` (`stable` by default, filled from every version: `dev-…` → `dev`,
  a pre-release → `beta`); run `db:migrate`.
- `WarpEngine::Catalog::Release.latest_non_dev` is gone: `WarpEngine::Catalog::Release.latest(releases, channel:)`
  takes its place. A pre-release is no longer the latest release, nor offered by the outlets.
- The catalog API lists no development builds any more and gives every release its `channel`;
  `?channel=beta` lets a newer pre-release be the latest.
- New: `rake warp_engine:releases:prune_dev`, pull request preview comments (forge token with
  `write:issue`).

## Upgrading to 3.9

- `/play-preview` takes only `payload=message`; the loopback payload URL (3.7) is gone, browsers
  refuse it. The page keeps the host's `X-Frame-Options` again: nothing frames it.

## Upgrading to 3.8.2

- An EmulatorJS page starts the game at once only where the browser lets audio start without a
  click (`navigator.getAutoplayPolicy`); elsewhere (an editor's panel, a first visit) it shows
  EmulatorJS's start button, because a core whose audio cannot start draws nothing.

## Upgrading to 3.8

- The runtime page templates run as module scripts and take the payload from a `message`
  handoff in preview mode; `/play` pages behave as before.

## Upgrading to 3.7

- New, optional: `forge` (for scaffolding) and the `warp_engine.scaffold` notification.
- `GET /play-preview/...` is drawn with the catalog routes (the `wecp` outlet).

## Upgrading to 3.6

- Two migrations, both adding a column (`device_grants.scopes`, `releases.commit_sha`):
  run `db:migrate`.
- The generated publish step sends `commit=$CI_COMMIT_SHA`; an older engine ignores it.
- The admin gets a *Tool Sign In* page (not in the menu, reached through the tool's link).

## Upgrading to 3.4

- **A folder per release**: uploads land in `<name>/<version>/` and an unpacked kind
  is a folder named after the kind (`html/`, `docs/`); see [File layout](#file-layout).
  After deploying, run `bin/rails warp_engine:files:restructure DRY_RUN=1`, read the
  list, then run it without `DRY_RUN`. The old flat URLs redirect to the new ones.
- **`AssetKind#asset_name`** of an unpacked kind is the kind name (`html`), no longer
  `<name>-<version><unpack_to>`; `unpack_to` only names the old flat folder.
- **LÖVE web builds** set `<base href="/file/<name>/<version>/html/">`.
- A legacy `Updatable` service's `full_path` is in the release's folder during
  `update`.

## Upgrading to 3.3

- **C64 and Plus/4 take no `html` build**: they play in the EmulatorJS runtime. A
  publish soft-deletes a leftover `html` asset of theirs; run `runtimes:migrate` and
  `runtimes:prune_html` first if their releases still play from html folders.
- **A licence notice beside every runtime**: `runtimes:install` writes the
  runtime's `LICENSES.txt` into each installed version (an uploaded one too), and the
  player page links it (`<link rel="license">`). A runtime of your own names its
  notice with `notice`.

## Upgrading to 3.2

- **DOS plays on the web**: the `dos` platform binds to EmulatorJS with the
  `dosbox_pure` core (cross-origin isolated). Run `runtimes:install` for the core
  and `compression/extractzip.js`; new DOS releases bind on publish, the old ones
  with `runtimes:migrate UNPLAYED=1 PLATFORMS=dos` (leave out the programs that
  need a network with `EXCLUDE=`, or give them `"web": { "enabled": false }`).

## Upgrading to 3.1

- **Migrate**: `runtime_versions`, `runtime_components`, and `releases.runtime_version_id`,
  `web_binding`, `web_options`. Nothing changes for a release until a runtime is
  installed: run `bin/rails warp_engine:runtimes:install` (it downloads EmulatorJS
  4.2.3 with the cores the platforms need, about 10 MB).
- From then on new C64 and Plus/4 releases play in EmulatorJS (`playUrl` is
  `/play/...`); the old ones keep their `html` folders until `runtimes:migrate`.
- The catalog API adds `playUrl` and `players` to every release; `htmlFolderPath`
  stays. `webPlayableRelease` now counts a release that plays in a runtime.
- `metadata.json` may carry a `web` section; it goes to the release, not the software.

## Upgrading to 3.0.3

- **ActiveAdmin 4 hosts boot again.** The engine registers its admin stylesheet and
  script only where ActiveAdmin has a registry (3.x); on 4.x the host links them in
  its `_html_head` (see *Admin integration*).
- **SysInfo without CI settings.** An adapter with no URL or API token answers the
  live check as not configured instead of failing the page.

## Upgrading to 3.0.1

Nothing for a host that is already running. A new one can be installed again:
`rails g warp_engine:install` writes the base tables as
`20260805000000_create_warp_engine_tables.rb`, before the engine's own migrations, and
those add the rest. Rails 8.1 is required (the engine's migrations always were 8.1).

## Upgrading to 3.0

- **No emoji in the admin.** The menu parent is `WarpEngine` (was `🌀 WarpEngine`) and
  the items carry plain labels; a host resource that hung under the old parent moves
  with `menu parent: "WarpEngine"`. `WarpEngine::Admin::FileIcon.for` returns a
  `WarpEngine::Admin::Icons` name (`:folder`, `:gamepad`, …), `FileIcon.svg` the icon.
- **The engine brings its admin assets.** `warp_engine/admin.css` and
  `warp_engine/admin.js` are registered with ActiveAdmin and precompiled; drop the
  copies of the file manager's styles (`fm-*`) and its picker script from the host.
  The picker takes the root from the server, so it no longer assumes `/softwares`.
- **Theme tokens.** The engine's pages read the host's `--c-*` custom properties
  (see *Admin integration*); the SysInfo page uses the system font stack.

## Upgrading to 2.0

The layers were made to agree with each other; a host that only uses the `shelf` and
`outlet` DSL and the public API changes nothing but its rake calls.

- **Shelves are outlets in full.** `config.shelves`, `WarpEngine::Shelves`,
  `WarpEngine::ShelfService`, `WarpEngine::ShelfPreview` and `rake warp_engine:shelves:*`
  are gone. `shelf :c64, ...` still works and stores an outlet of the type `shelf` in
  `config.outlets`, keyed by its platform (`key:` names another); a `|c|` block sets
  `c.outlets = [{ key: "c64", type: "shelf", platform: "c64", ... }]`. Use
  `rake warp_engine:outlets:{check,sync}`, `WarpEngine::Outlets::Shelf::Builder` and
  `WarpEngine::Outlets::Shelf::Preview`.
- **`GET /api/service` has no `shelves` field**: a shelf's `kinds`, `layout`, `index` and
  `urls` are in its entry under `outlets`, whose `key` is now the shelf key (`c64`), not
  its path.
- **Every outlet type has one shape** (see *Outlets*): the catalog API draws its own
  routes (`Outlets::Wecp.draw_routes`), the Assembly64 search moved to
  `Outlets::Assembly64::Catalog`, and an outlet with an unknown option fails the boot.
- **Deleting is a soft delete everywhere**: the Admin API, the admin screens (also the
  batch action) and a nested `_destroy` set `deleted_at` on a software, release, asset,
  external or platform link instead of removing the row. Creating one again under its unique key
  (a software's name, a release's version, an asset's kind) — a publish, the Admin API,
  the admin's new software — brings the deleted row back (2.0.1).
- **Outlets refresh in a job**, `WarpEngine::OutletRefreshJob`, on the host's ActiveJob
  queue, instead of inside the save or the publish request.
- **Gone aliases**: `Outlets::ConfigurationError`, `DownloadService::Denied` — rescue
  `WarpEngine::ConfigurationError` and `WarpEngine::AccessDenied`.
- **Renamed**: `AssetCoverage` is `AssetCoverageService`,
  `SoftwareHighlightedService#index` is `#show`, `FileService#show` takes `path:` (the
  `FileShowInputDto` is gone) and names a folder's index page instead of a URL,
  `Platforms::MissingAssetsError` lives beside the platform concerns, `AccessPolicy` in
  `access_policy.rb`.

## Upgrading to 1.12

Nothing a host has to change; the internals moved apart.

- **Platforms are definitions.** The built-in platform service classes
  (`WarpEngine::Platforms::<Name>::Service`) and the `Builds::*` concerns are gone;
  `Platform#publish` replaces `platform.service.update`, and `Platform#service_class` is
  no more. A host platform registers with a block (see *Platforms of your own*); the
  `service:` form still works, deprecated.
- **One CI-neutral template per platform**, `app/modules/ci/lib/platforms/`, instead of
  one per platform and adapter; `Ci::PipelineConfig::BUILT_KINDS` and `VERSION_SOURCES`
  are gone (`Platform#built_kinds`, `Platform#version_source`). The rendered pipelines
  have the same steps, images, events and artifacts; the upload step now sends every kind
  the platform accepts when it is there, and copies `metadata.json` when the build did not.
- **One error hierarchy.** Everything the engine raises on purpose is a
  `WarpEngine::Error`; `Shelves::ConfigurationError`, `Outlets::ConfigurationError` and
  `AdminApi::ConfigurationError` are all `WarpEngine::ConfigurationError`.
- **Shelves live under the shelf outlet**: `WarpEngine::Outlets::Shelf::Definitions`
  (`WarpEngine::Shelves` is its alias), with `IndexFile` and the `Layouts` beside it;
  `ShelfService` only plans and orchestrates. The unused `Shelves.refresh` is gone —
  `Outlets.refresh` does it.
- **Unpacking refuses a zip entry outside its directory** (`../`), which the upload's
  web build or docs zip could otherwise write anywhere in the file container.

## Upgrading to 1.11

- **Shelves are outlets.** Nothing to change: `shelf` and `WarpEngine::Shelves` work as
  before, and the shelf files are the same byte for byte. `GET /api/service` adds
  `outlets` beside `shelves`.
- **`ShelfRefreshing` is `OutletRefreshing`**, and the private hook it calls is
  `outlet_platform` (was `shelf_platform`). Only a host that included the concern in a
  model of its own needs to follow.

## Upgrading to 1.9

- **Releases come from tags, and the pipeline makes them.** A push no longer
  publishes; it builds and tags (see *When a pipeline publishes: tags*). Every
  Woodpecker repo needs the `gitea_token` secret, every GitLab project a `TAG_TOKEN`
  variable, before its next pipeline — a missing secret stops the pipeline. A repo
  that should publish on every push says `release: push` in its marker.
- **The default branch is the repo's**, not `main` or `master`: a repo whose default
  branch is `develop` publishes its version from `develop`.
- **`/build/publish` refuses an older version** than the newest published, with `409`.
- **A platform service's `release_rule` is `nil`** unless it sets one (it was `"push"`).

## Upgrading to 1.7

- **The shared `version` step.** Templates no longer carry a version step; the engine
  adds one (see *Steps every pipeline shares*). A version tag that does not match the
  version in the source now fails the pipeline, and a build with no version is
  `dev-<commit>` (it was the bare commit hash, published as a release).
- **`forge_release` works on every platform**, as the shared `release` step. `dos-release`
  is gone from the dos builder; `dos-pack` writes `.release-assets` instead.
- **No `store:` step.** The dos pipeline no longer sends folders anywhere over SSH: a
  `folders` shelf builds the store from the catalog. Drop `store:` from the `dos` entry
  and `store_secret` from markers, and add the shelf. The uploaded metadata keeps its
  `dos` block (it was stripped), so a release published before 1.7 needs its
  `<name>-<version>.metadata.json` given the block back, or a new release, before it can
  go on a folders shelf.
- **Step names.** `artifact` is `upload` on c64, plus4, ebitengine and dos; `package` is a
  release step under `release: tag`.
- **`shelves`' `kind` may be a list**, and a `Shelf` has `kinds` (not `kind`), `layout`
  and `urls`.
- **LÖVE pipelines no longer upload `<name>-<version>.love.zip`**, which no asset kind took.

## Upgrading to 1.5

- **The templates hold no host's addresses.** The ebitengine and phaser browser
  builds took their `index.html` from Teletype Games' forge; now they take the
  platform entry's `web_shell:` URL, or the repo's own `web/index.html` without one.
  The LÖVE macOS bundle id is `<bundle_id_prefix>.<name>`, `org.warpengine` by default
  (it was `org.teletypegames`). Set both in the CI adapter's `platforms:` to keep a
  pipeline as it was.
- **A publish without the platform's required kind answers `422`** instead of recording
  a release without it (the `cartridge` on tic80, c64, plus4 and dos; `html` elsewhere).
- **A c64 or plus4 release without a browser player publishes**; before, it failed.
- `WarpEngine::Platform::NAMES` is the built-in list; `Platform.names` adds the ones a
  host registers, and is what to call.

## Behavioral notes

- Every model is soft-deleted: a `deleted_at` column and the `kept` / `discarded` scopes
  of `WarpEngine::SoftDeletable`. Since 0.10 there is no `default_scope`, so a query does
  not filter by itself: a host asks for `WarpEngine::Catalog::Software.kept`, and a host upgrading
  from 0.9 or earlier adds `.kept` where it relied on the default scope.
- The JSON shape is stable and intentionally bug-compatible with the project's
  former Go backend (Go zero-time timestamps, camelCase keys, legacy flat
  path fields).
- Model extension points: `ActiveSupport.on_load(:warp_engine_<model>)` hooks.
- **A software has one pipeline, and the newest assignment wins.** `Software#pipeline` is
  a `has_one`, so two pipelines pointing at the same software is not an error the database
  catches — it is a link that silently does nothing, with the software still showing
  whichever row came first. Assigning a software that another pipeline holds therefore
  *moves* it: the previous holder is left without one, the admin says which one it took it
  from, and `Pipeline#software_taken_from` carries that list for anything else that cares.
  Deliberately a callback rather than a unique index: rows here are soft-deleted, and a
  unique index counts deleted rows, so a pipeline removed last year would block its
  software from ever being linked again.

## Tests

The engine ships an RSpec suite running against a bundled dummy app:

```sh
bundle install
bundle exec rake app:db:prepare RAILS_ENV=test
bundle exec rspec
```

## Development

This repository is a **read-only split mirror** — development happens in the
[`services/teletypegames`](https://git.teletypegames.org/services/teletypegames)
monorepo under `libs/ruby/warp_engine`, and CI republishes the mirror on every
change. Please do not open pull requests against the mirror.

Two rules the monorepo's pipeline enforces before anything is mirrored or
published:

- **Every commit that touches the engine raises `WarpEngine::VERSION`.** A
  pre-commit hook checks it locally, the pipeline's first step checks it again
  over the pushed commits. The same pipeline releases a version that is not out
  yet and tags it `warp_engine-vX.Y.Z` when everything is published.
- **RuboCop is green** (`.rubocop.yml`, rubocop-rails-omakase), and the suite
  passes — in that order, before the gem is built.

## License

MIT — see [`LICENSE`](LICENSE). Copyright (c) 2026 Teletype Games.
