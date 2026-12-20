require "ripper"
require "set"

module WarpEngine
  # Checks that the engine's code keeps to its modules and layers
  # (<tt>app/modules/MODULE/LAYER</tt>, see the README's *Modules and layers*):
  #
  # [layers]   a module holds only the known layer folders
  #            (WarpEngine::RELOADABLE_LAYERS, +lib+, +active_admin+)
  # [queries]  only the +repositories+ and +models+ layers call a model class
  #            (WarpEngine::Catalog::Software.where, Feeds::Sync::Peer.find, a scope);
  #            the rest asks a repository, the rake tasks (<tt>lib/tasks/*.rake</tt>)
  #            too. Building a record (+new+) and reading the model's metadata
  #            (QUERY_FREE) are not queries.
  # [modules]  a module refers only to the modules DEPENDENCIES allows it
  #
  # Run it with <tt>rake warp_engine:layers:check</tt>; the engine's own specs
  # run it too.
  #
  #   problems = WarpEngine::LayerCheck.new.problems
  #   problems.each { |problem| puts problem }
  class LayerCheck
    # The folders a module may hold besides its reloadable layers.
    OTHER_LAYERS = %w[lib active_admin].freeze

    # The class methods of a model that read no rows: building, naming and
    # the model's metadata.
    QUERY_FREE = %w[
      new model_name table_name name human_attribute_name column_names columns_hash attribute_names
      reflect_on_association reflect_on_all_associations primary_key transaction defined_enums
      base_class polymorphic_name arel_table sanitize_sql_like to_s const_get
    ].to_set.freeze

    # The modules each module may refer to, besides itself and +core+. A
    # module of a group is named by its path (<tt>feeds/sync</tt>), a group's
    # shared folder by the group's name (+feeds+).
    DEPENDENCIES = {
      "access" => %w[admin catalog ci feeds/sync],
      "admin" => %w[access catalog ci clients feeds feeds/activity_pub feeds/assembly64 feeds/directory feeds/forks feeds/sync feeds/wecp local platform publish],
      "catalog" => %w[access admin feeds feeds/activity_pub feeds/forks feeds/sync platform publish],
      "ci" => %w[access admin catalog local platform],
      "clients" => %w[admin catalog platform],
      "core" => %w[access admin catalog ci clients feeds feeds/activity_pub feeds/forks feeds/indie2go feeds/sync local platform],
      "feeds" => %w[access admin catalog clients feeds/activity_pub feeds/forks feeds/indie2go feeds/sync feeds/wecp platform],
      "feeds/activity_pub" => %w[admin catalog feeds feeds/forks feeds/sync platform],
      "feeds/assembly64" => %w[catalog feeds],
      "feeds/directory" => %w[catalog feeds platform],
      "feeds/forks" => %w[admin catalog feeds],
      "feeds/rss" => %w[catalog feeds platform],
      "feeds/llms_txt" => %w[admin catalog clients feeds],
      "feeds/indie2go" => %w[catalog feeds platform],
      "feeds/sync" => %w[access admin catalog feeds platform publish],
      "feeds/wecp" => %w[clients feeds],
      "local" => %w[catalog ci feeds/sync publish],
      "platform" => %w[access admin catalog ci clients feeds publish],
      "publish" => %w[access admin catalog ci feeds feeds/sync platform]
    }.freeze

    # One finding: the +rule+ (+:layers+, +:queries+ or +:modules+), the
    # +file+ relative to the gem and what is wrong (+message+).
    class Problem < ::Data.define(:rule, :file, :message)
      # Returns the problem as one line: <tt>file: [rule] message</tt>.
      def to_s = "#{file}: [#{rule}] #{message}"
    end

    # The modules' directory the check reads.
    attr_reader :root

    # Creates a check of the modules under +root+ (WarpEngine::MODULES_DIR).
    def initialize(root = WarpEngine::MODULES_DIR)
      @root = root.to_s
    end

    # Returns every Problem, sorted by file; empty when the code keeps to the
    # rules.
    def problems
      @problems = []
      @dependencies = {}
      check_layers
      files.each { |file| check_file(file) }
      task_files.each { |file| check_task(file) }
      @problems.sort_by { |problem| [ problem.file, problem.rule.to_s, problem.message ] }
    end

    # Returns the module dependencies found, module name to the names of the
    # modules it refers to (the graph DEPENDENCIES is checked against).
    def dependencies
      problems
      @dependencies.transform_values { |set| set.to_a.sort }.sort.to_h
    end

    private

    def folders(dir) = Dir.children(dir).select { |entry| File.directory?(File.join(dir, entry)) }.sort

    def modules
      @modules ||= folders(root).flat_map do |mod|
        WarpEngine::MODULE_GROUPS.include?(mod) ? folders(File.join(root, mod)).map { |sub| "#{mod}/#{sub}" } : [ mod ]
      end
    end

    def key_of(path) = path.delete_suffix("/#{WarpEngine::SHARED_FOLDER}")

    def namespaces
      @namespaces ||= begin
        keys = modules.map { |path| key_of(path) }
        WarpEngine::MODULE_GROUPS.each do |group|
          keys += Dir.glob(File.join(root, group, "*.rb")).map { |file| "#{group}/#{File.basename(file, '.rb')}" }
        end
        keys.uniq.to_h do |key|
          names = key.split("/").reject { |part| part == "core" }.map { |part| camelize(part) }
          [ key, names ] #: [String, Array[String]]
        end
      end
    end

    def files = Dir.glob(File.join(root, "**", "*.rb")).sort

    def gem_root = File.dirname(File.dirname(root))

    def task_files = Dir.glob(File.join(gem_root, "lib", "tasks", "*.rake")).sort

    def relative(file) = file.delete_prefix("#{gem_root}/")

    def check_layers
      allowed = WarpEngine::RELOADABLE_LAYERS + OTHER_LAYERS
      modules.each do |mod|
        folders(File.join(root, mod)).each do |layer|
          next if allowed.include?(layer)

          @problems << Problem.new(rule: :layers, file: relative(File.join(root, mod, layer)), message: "#{layer} is no layer")
        end
      end
    end

    def locate(file)
      path = file.delete_prefix("#{root}/").delete_suffix(".rb")
      mod = modules.select { |candidate| path.start_with?("#{candidate}/") }.max_by(&:size)
      return [ path, "lib", [] ] unless mod

      layer, *rest = path.delete_prefix("#{mod}/").split("/")
      [ key_of(mod), layer, rest ] #: [String, String, Array[String]]
    end

    def check_file(file)
      mod, layer, = locate(file)
      sexp = Ripper.sexp(File.read(file)) or return
      Walker.new(self, mod, layer, relative(file)).walk(sexp, [])
    end

    def check_task(file)
      sexp = Ripper.sexp(File.read(file)) or return
      Walker.new(self, nil, "tasks", relative(file)).walk(sexp, [])
    end

    # Records a call of +method+ on the model +model+ made in +file+.
    def query(file, model, method)
      @problems << Problem.new(rule: :queries, file: file, message: "#{model}.#{method} outside a repository")
    end

    # Records a reference from module +from+ to module +to+ made in +file+.
    def reference(file, from, to)
      return if from.nil? || to == from || to == "core"

      (@dependencies[from] ||= Set.new) << to
      return if DEPENDENCIES.fetch(from, []).include?(to)

      @problems << Problem.new(rule: :modules, file: file, message: "#{from} refers to #{to}")
    end

    def declarations
      @declarations ||= files.each_with_object(Set["WarpEngine"]) { |file, set| declare(Ripper.sexp(File.read(file)), [], set) }
    end

    def models
      @models ||= modules.flat_map { |mod| Dir.glob(File.join(root, mod, "models", "*.rb")) }.select { |file| File.read(file).include?("< ApplicationRecord") }
                     .to_set { |file| constant_of(file) }
    end

    def constant_of(file)
      mod, _layer, rest = locate(file)
      ([ "WarpEngine" ] + namespaces.fetch(mod, []) + rest.map { |segment| camelize(segment) }).join("::")
    end

    def camelize(word) = word.split("_").map(&:capitalize).join

    def module_of(constant)
      segments = constant.split("::")
      return nil unless segments[0] == "WarpEngine" && segments[1]

      namespaces.select { |_key, names| names.any? && segments[1, names.size] == names }
                .max_by { |_key, names| names.size }&.first || "core"
    end

    def declare(node, nesting, set)
      return unless node.is_a?(Array)

      if %i[module class].include?(node[0]) && (name = Walker.const_path(node[1]))
        constant = [ nesting.last, name ].compact.join("::")
        set << constant
        declare(node[0] == :module ? node[2] : node[3], nesting + [ constant ], set)
      else
        set << [ nesting.last, node[1][1][1] ].compact.join("::") if constant_assignment?(node)
        node.each { |child| declare(child, nesting, set) }
      end
    end

    def constant_assignment?(node)
      node[0] == :assign && node[1].is_a?(Array) && node[1][0] == :var_field && node[1][1].is_a?(Array) && node[1][1][0] == :@const
    end

    def resolve(path, nesting)
      segments = path.split("::")
      return path if segments[0] == "WarpEngine"

      nesting.reverse_each do |scope|
        candidate = "#{scope}::#{segments[0]}"
        return ([ candidate ] + segments.drop(1)).join("::") if declarations.include?(candidate)
      end
      nil
    end

    # Walks one file's syntax tree with the lexical nesting, reporting model
    # queries and module references to the LayerCheck.
    class Walker
      # Returns the constant path of a Ripper node (<tt>"Sync::Peer"</tt>), or
      # +nil+ when the node is no plain constant path.
      def self.const_path(node)
        return nil unless node.is_a?(Array)

        case node[0]
        when :var_ref, :const_ref, :top_const_ref then node[1][0] == :@const ? node[1][1] : nil
        when :const_path_ref
          parent = const_path(node[1])
          parent && node[2][0] == :@const ? "#{parent}::#{node[2][1]}" : nil
        end
      end

      # Creates a walker of +file+ (relative to the gem), in module +mod+ and
      # layer +layer+, reporting to +check+.
      def initialize(check, mod, layer, file)
        @check = check
        @mod = mod
        @file = file
        @queries = !%w[models repositories].include?(layer)
      end

      # Walks +node+ inside the lexical +nesting+ (an Array of constant names).
      def walk(node, nesting)
        return unless node.is_a?(Array)
        return walk_namespace(node, nesting) if namespace?(node)

        check_call(node, nesting)
        return if constant_reference(node, nesting)

        node.each { |child| walk(child, nesting) }
      end

      private

      def namespace?(node) = %i[module class].include?(node[0]) && self.class.const_path(node[1])

      def walk_namespace(node, nesting)
        constant = [ nesting.last, self.class.const_path(node[1]) ].compact.join("::")
        walk(node[2], nesting) if node[0] == :class
        walk(node[0] == :module ? node[2] : node[3], nesting + [ constant ])
      end

      def check_call(node, nesting)
        return unless @queries

        call = node
        return unless %i[call command_call].include?(call[0]) && call[3].is_a?(Array)

        path = self.class.const_path(call[1]) or return
        constant = @check.send(:resolve, path, nesting)
        method = call[3][1]
        return unless constant && @check.send(:models).include?(constant) && !QUERY_FREE.include?(method)

        @check.send(:query, @file, constant.delete_prefix("WarpEngine::"), method)
      end

      def constant_reference(node, nesting)
        return false unless %i[var_ref const_path_ref top_const_ref].include?(node[0])

        path = self.class.const_path(node) or return false
        constant = @check.send(:resolve, path, nesting)
        target = constant && @check.send(:module_of, constant)
        @check.send(:reference, @file, @mod, target) if target
        true
      end
    end
  end
end
