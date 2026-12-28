require "active_job/railtie"
require "zeitwerk"

require "blueprinter"
require "apipie-rails"
require "hailing_frequencies"
require "rails-i18n"

require "warp_engine/version"

# WarpEngine is the mountable Rails engine behind a game catalog: it ingests CI
# builds of software titles, stores their releases and assets, and serves them
# through the catalog API, the admin API and the ActiveAdmin screens.
#
# The host configures it once in an initializer:
#
#   WarpEngine.configure do
#     file_container_path Rails.root.join("storage/files")
#     site_url "https://games.example.org"
#   end
#
# The pluggable parts (storage, images, CI, access policy) are reached through
# the module accessors below; each falls back to the engine's default adapter.
module WarpEngine
  # Returns the table name prefix for the engine's models: the empty string,
  # so the engine's tables carry no +warp_engine_+ prefix.
  def self.table_name_prefix
    ""
  end

  # Returns the process-wide WarpEngine::Configuration, creating it with its
  # defaults on first use.
  def self.config
    @config ||= Configuration.new
  end

  # Configures the engine. A block without arguments is evaluated with the
  # WarpEngine::Configuration::DSL; a block taking one argument is yielded the
  # WarpEngine::Configuration itself:
  #
  #   WarpEngine.configure { site_url "https://games.example.org" }
  #   WarpEngine.configure { |config| config.file_container_path = "/srv/files" }
  #
  # Returns the result of the block.
  def self.configure(&block)
    block.arity.zero? ? Configuration::DSL.apply(config, &block) : yield(config)
  end

  # Returns +true+: the engine emits the <tt>warp_engine.publish</tt>
  # ActiveSupport notification whenever a release is published, so hosts may
  # subscribe to it.
  def self.instruments_publish?
    true
  end

  # Returns the configured storage adapter (see WarpEngine::Storage.adapter).
  def self.storage
    Storage.adapter
  end

  # Returns the configured image adapter (see WarpEngine::Catalog::Images.adapter).
  def self.images
    WarpEngine::Catalog::Images.adapter
  end

  # Returns the configured CI adapter (see WarpEngine::Ci.adapter).
  def self.ci
    Ci.adapter
  end

  # Returns the configured access policy (see WarpEngine::Access::Policy.current).
  def self.access_policy
    WarpEngine::Access::Policy.current
  end

  # Returns +true+ when the host configured an +access_token_owner_class+, which
  # enables client sign-in and subject authentication.
  def self.identity_configured?
    config.access_token_owner_class.present?
  end

  # The layers of a module (<tt>app/modules/MODULE/LAYER</tt>) that the host's
  # Rails autoloader loads and reloads; WarpEngine::Engine pushes each of them
  # into the module's namespace. The rest of a module is its +lib+: what
  # WarpEngine.loader loads once, when the gem is required.
  RELOADABLE_LAYERS = %w[controllers models repositories services serializers dtos forms jobs concerns].freeze

  # The layer of a module that holds its ActiveAdmin resources, loaded by
  # ActiveAdmin rather than by an autoloader.
  ACTIVE_ADMIN_LAYER = "active_admin".freeze

  # The modules' directory: <tt>app/modules</tt> of the gem.
  MODULES_DIR = File.expand_path("../app/modules", __dir__) # steep:ignore ArgumentTypeMismatch

  # The modules made of modules: each folder of <tt>app/modules/feeds</tt> is
  # a module of its own (+feeds/sync+ is WarpEngine::Feeds::Sync), except its
  # SHARED_FOLDER.
  MODULE_GROUPS = %w[feeds].freeze

  # The folder of a module group that holds what its modules share; it is the
  # group's own namespace (+feeds/shared+ is WarpEngine::Feeds), the way +core+
  # is WarpEngine itself.
  SHARED_FOLDER = "shared".freeze

  # Returns the paths of the modules under MODULES_DIR, sorted: +core+,
  # +catalog+, …, and for a group of MODULE_GROUPS each of its folders
  # (<tt>feeds/shared</tt>, <tt>feeds/sync</tt>, …).
  def self.module_paths
    folders = ->(dir) { Dir.children(dir).select { |entry| File.directory?(File.join(dir, entry)) } }
    folders.call(MODULES_DIR).flat_map do |mod|
      MODULE_GROUPS.include?(mod) ? folders.call(File.join(MODULES_DIR, mod)).map { |sub| "#{mod}/#{sub}" } : [ mod ]
    end.sort
  end

  # Returns the constant names of the namespace of the module at +path+ (see
  # #module_paths) below WarpEngine: <tt>[]</tt> for +core+, <tt>["Feeds"]</tt>
  # for <tt>feeds/shared</tt>, <tt>["Feeds", "Sync"]</tt> for <tt>feeds/sync</tt>.
  def self.module_namespace(path)
    path.split("/").reject { |part| [ "core", SHARED_FOLDER ].include?(part) }
        .map { |part| loader.inflector.camelize(part, MODULES_DIR) }
  end

  # Returns the Zeitwerk loader of the code that is loaded once: the modules'
  # files (<tt>app/modules/MODULE.rb</tt>) and their +lib+ layers, the +core+
  # module's into WarpEngine itself.
  def self.loader
    @loader ||= Zeitwerk::Loader.new.tap do |loader|
      loader.tag = "warp_engine"
      loader.inflector.inflect(
        "dsl" => "DSL", "access_control_dsl" => "AccessControlDSL", "activity_pub_dsl" => "ActivityPubDSL", "additional_resource_dsl" => "AdditionalResourceDSL",
        "admin_api_dsl" => "AdminApiDSL", "ci_dsl" => "CIDSL", "forks_dsl" => "ForksDSL", "indie2go_dsl" => "Indie2goDSL", "local_dsl" => "LocalDSL",
        "schema_dsl" => "SchemaDSL", "sync_dsl" => "SyncDSL"
      )
      loader.push_dir(MODULES_DIR, namespace: WarpEngine)
      loader.collapse("#{MODULES_DIR}/core")
      loader.collapse("#{MODULES_DIR}/*/lib")
      MODULE_GROUPS.each do |group|
        loader.collapse("#{MODULES_DIR}/#{group}/#{SHARED_FOLDER}")
        loader.collapse("#{MODULES_DIR}/#{group}/*/lib")
      end
      (RELOADABLE_LAYERS + [ ACTIVE_ADMIN_LAYER ]).each do |layer|
        loader.ignore("#{MODULES_DIR}/*/#{layer}")
        MODULE_GROUPS.each { |group| loader.ignore("#{MODULES_DIR}/#{group}/*/#{layer}") }
      end
      loader.ignore("#{MODULES_DIR}/core/lib/errors.rb")
      loader.ignore("#{MODULES_DIR}/platform/lib/builtin.rb")
      loader.ignore("#{MODULES_DIR}/platform/lib/graphics/*.rb")
      loader.ignore("#{MODULES_DIR}/platform/lib/runtime/builtin.rb")
    end
  end
end

require_relative "../app/modules/core/lib/errors"
WarpEngine.loader.setup
WarpEngine.loader.eager_load
Dir[File.join(WarpEngine::MODULES_DIR, "platform/lib/graphics/*.rb")].sort.each { |file| require file }
require_relative "../app/modules/platform/lib/runtime/builtin"
require_relative "../app/modules/platform/lib/builtin"
