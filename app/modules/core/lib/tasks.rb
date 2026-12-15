module WarpEngine
  # What the engine's rake tasks (<tt>lib/tasks</tt>) share: reading the
  # environment variables they take, and stopping with a message on
  # standard error and exit status 1 (#fail!) when one is missing or wrong.
  # A task calls services and repositories, never a model class
  # (WarpEngine::LayerCheck checks the task files too).
  #
  #   ttl = WarpEngine::Tasks.integer("TTL_DAYS", 30)
  #   WarpEngine::Tasks.fail!("no such peer") if peer.nil?
  module Tasks
    module_function

    # Returns +true+ when the variable +name+ is <tt>1</tt>.
    def flag?(name) = ENV[name] == "1"

    # Returns +true+ when <tt>DRY_RUN=1</tt>: the task only lists what it would do.
    def dry_run? = flag?("DRY_RUN")

    # Returns the variable +name+; stops the task (#fail!) when it is blank,
    # naming the variable and +hint+.
    def env!(name, hint = nil)
      value = ENV[name].presence
      fail!("Set #{name}#{" (#{hint})" if hint}") if value.nil?
      value
    end

    # Returns the variable +name+ as an Integer, +default+ when it is blank;
    # stops the task (#fail!) on a value that is not a whole number.
    def integer(name, default)
      value = ENV[name].presence
      return default if value.nil?

      Integer(value, 10)
    rescue ArgumentError
      fail!("#{name} must be a whole number, not #{value.inspect}")
    end

    # Returns the comma separated values of the variable +name+, stripped, or
    # +nil+ when it is blank.
    def list(name) = ENV[name].to_s.split(",").map(&:strip).reject(&:empty?).presence

    # Stops the task: writes +message+ to standard error and exits with
    # status 1 (+SystemExit+).
    def fail!(message) = abort(message.to_s)

    # Writes +content+ to the file +path+ readable by its owner only (mode
    # 0600): the file is created with that mode, and an existing one gets it
    # before anything is written. Returns +path+.
    def write_private(path, content)
      File.open(path, File::WRONLY | File::CREAT | File::TRUNC, 0o600) do |file|
        file.chmod(0o600)
        file.write(content)
      end
      path
    end
  end
end
