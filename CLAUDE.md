# CLAUDE.md

WarpEngine: the mountable Rails engine behind the teletypegames catalog.
`README.md` is the user guide; the API reference is the RDoc published to the
wiki at https://wiki.teletypegames.org/rdoc/warp_engine/latest/ with every
release.

## Documenting code: write for RDoc

The rest of the teletypegames repo keeps no explanatory comments, and that
still holds inside method bodies here. The exception is the RDoc comment: the
API reference is generated from `app/` and `lib/`, and CI fails below 100%
coverage. Every change keeps the engine fully documented:

- Every class, module, constant, attribute (`attr_*`) and public or protected
  method gets an RDoc comment directly above it. Private methods are not
  required, but document them when the behaviour is not obvious.
- Say what the thing is or does, its arguments, its return value, the
  exceptions it raises and side effects (records written, jobs enqueued, HTTP
  status rendered). For controller actions name the route and the response.
  Not its history: the why of a change goes in the commit.
- Use RDoc markup, not Markdown or YARD tags: `+code+` for a single word,
  `<tt>code with spaces</tt>`, `*bold*`, `_emphasis_`, cross-references by
  name (`WarpEngine::Catalog::Software`, `#call`), labelled lists for options:

    # Upserts the release of +software+ from the CI upload.
    #
    # [software] the WarpEngine::Catalog::Software being released
    # [version]  the version string from metadata.json
    #
    # Returns the saved WarpEngine::Catalog::Release. Raises
    # WarpEngine::UpdaterError when the upload has no metadata.

- Examples go in an indented block (two extra spaces after the `#`).
- One comment above an `attr_reader :a, :b` line documents all names on it;
  give each constant its own comment.
- Do not hide things from RDoc with `:nodoc:` to reach the coverage; make a
  helper `private` instead if it is not part of the API.
- Check before committing (rubocop must stay clean too):

    rdoc -C -x templates app lib     # must print 100.00% documented

## Types: RBS and Steep

The whole engine is typed (`sig/`, see *Types (RBS)* in the README) and Steep checks it
at the strict level; a method without a signature is an error.

- `sig/warp_engine/` mirrors `app/modules/` file by file (`lib/` mirrors into `sig/`);
  a change to a method's parameters or return changes its signature in the same commit,
  a new file gets its mirror file.
- `sig/rbs_rails/` is generated: never edit it. After a migration run
  `RAILS_ENV=test bundle exec rake types:models`. A model's own methods go in its mirror
  file (`sig/warp_engine/<module>/models/<model>.rbs`).
- `sig/` must resolve alone (it ships with the gem): no type that only `steep/stubs`
  declares. `steep/stubs` is for libraries without collection signatures; not shipped.
- Write code Steep can follow: `class X < Data.define(...)`, never `X = Data.define(...) do`
  (Steep crashes or hangs on the block); `case`/`is_a?`/nil checks and locals to narrow;
  a callable tested with `respond_to?(:call)`, never `is_a?(Proc)`; `#: Type`
  annotations; a named `# steep:ignore <Diagnostic>` only for a Steep limit (ActiveAdmin
  `controller do` methods, `index_by(&:x)`).
- Check before committing: `bundle exec rake types` (it also fails when Steep crashes on a
  file, which Steep itself reports as clean).

## Modules and layers

The code is organised by module, then layer: `app/modules/<module>/<layer>/`,
`<module>.rb` beside its folder, every layer folder loaded into the module's
namespace (`app/modules/catalog/services/download_service.rb` is
`WarpEngine::Catalog::DownloadService`; `core` is `WarpEngine` itself). Feed
types are modules of `feeds`: `app/modules/feeds/sync/jobs/push_job.rb` is
`WarpEngine::Feeds::Sync::PushJob`, and `feeds/shared` is `WarpEngine::Feeds`. Layers:
`controllers models repositories services serializers dtos forms jobs concerns`
(Rails, reloadable), `lib` (the gem's own Zeitwerk loader, not reloaded) and
`active_admin`. There is no presenter layer and no folder repeats the
namespace. README *Modules and layers* is the map.

`rake app:warp_engine:layers:check` (in the gem; `warp_engine:layers:check`
in a host) checks it, and `spec/modules/core/lib/layer_check_spec.rb` runs it:

- **layers**: a module folder holds only the layers above.
- **queries**: only `models` and `repositories` call a model class
  (`Software.where`, `Peer.create!`); everything else asks a repository,
  the rake tasks in `lib/tasks` too.
- **modules**: a module refers only to the modules
  `WarpEngine::LayerCheck::DEPENDENCIES` allows (a feed type is
  `feeds/TYPE`, the shared part `feeds`). A new edge is a deliberate change
  of that map.

Per layer:

- **Models** hold data rules only (associations, validations, scopes). They
  do not reach up into services or feeds; what both need (e.g. the name rules
  of `WarpEngine::Names`) lives in a neutral `lib` module. Soft-deletable
  records are only ever soft-deleted (`soft_delete!`, a nested `_destroy`
  included), never destroyed. `ApplicationRecord.model_name` keeps the names
  before the modules (param and route keys): a new model whose name differs
  from its class name without the module goes into `MODEL_NAMES`.
- **Repositories** (`<Model>Repository < ApplicationRepository`, `def
  self.model`) hold every query of a model, as methods named after what they
  find (`find_kept_by_name!`, `due_for_refresh`), not a `where` proxy. An
  instance takes an optional narrower scope; the class answers for a default
  instance. Model class methods that query or write belong here.
- **Services** are named `*Service`, except the parts of one (`Publish::*`)
  and the catalog's selection (`Catalog::Selection`). They take keyword
  arguments, return data or result objects (DTOs), raise their own errors
  (beside them, not in `errors.rb`), and know no routes or URLs.
- **Controllers** stay thin: parse the request, call one service, render. They
  share request parsing through concerns (`CatalogFilters`), the version header
  through `VersionHeader`, and use nested `module ... class` declarations.
  Routes keep the URLs and helper names and point at the module's controller
  (`to: "catalog/software#index"`).
- **Admin layers** (ActiveAdmin and the Admin API) are CRUD over the models
  through repositories; anything more than a save goes through a service. The
  admin pages bring their own styles and scripts
  (`app/assets/*/warp_engine/admin.*`), use no emoji (`WarpEngine::Admin::Icons`
  instead), no hardcoded colors (the host's `--c-*` tokens via `var(--we-*)`),
  and no host paths.
- **Feeds**: every type is a module of `feeds` with one shape —
  `app/modules/feeds/TYPE.rb` (options, `validate!`, `descriptor`,
  `draw_routes` or `sync!`, and the type's settings as class methods) plus
  its layers in `app/modules/feeds/TYPE/` (the objects that do the work in
  `lib`, taking the feed). What all feeds share is `app/modules/feeds/shared`.
  The catalog API (`Wecp`) draws its own routes too; only the build and CI
  endpoints stay in `config/routes.rb`.
- No compatibility aliases for renamed constants: rename, note it under
  *Upgrading* in the README, and bump the major version.

## Rake tasks

`lib/tasks/*.rake` stay thin: read the environment through
`WarpEngine::Tasks` (`dry_run?`, `flag?`, `list`, `integer`, `env!`), call
one service or repository, print. A missing or wrong variable stops the task
with `WarpEngine::Tasks.fail!` (a message on stderr, exit status 1), never
with a stack trace; a secret goes to a file through `Tasks.write_private`,
never to the screen. `spec/modules/core/lib/tasks_spec.rb` runs them.

## Releases

See the release flow in the repo's `.woodpecker/warp_engine.yaml`: bump
`lib/warp_engine/version.rb` and push to master. When the checks pass, the same
run publishes the gem and the RDoc, and sets the `warp_engine-vX.Y.Z` tag; do
not tag by hand.
