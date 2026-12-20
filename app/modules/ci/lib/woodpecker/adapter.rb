module WarpEngine
  module Ci
    # The Woodpecker CI provider: Ci::Woodpecker::Adapter, its API client, the
    # config extension signature check and the pipeline renderer with the bundled
    # <tt>platforms/<platform>/pipeline.yaml.erb</tt> templates.
    module Woodpecker
      # The CI adapter for Woodpecker CI. It talks to the Woodpecker API through a
      # Ci::Woodpecker::Client, serves generated pipelines as a Woodpecker
      # configuration extension (<tt>POST /build/config</tt>, httpsig-signed requests
      # checked by Ci::Woodpecker::SignatureVerifier) and renders them with
      # Ci::Woodpecker::PipelineConfig.
      class Adapter
        # The pipeline events a secret created by #secret_set is available to.
        SECRET_EVENTS = %w[push tag deployment].freeze

        # The Woodpecker server URL, the owner whose repositories the catalog builds,
        # and the catalog URL the generated pipelines upload to (each +nil+ when unset).
        attr_reader :url, :repo_owner, :update_server

        # Creates the adapter. Blank values count as unset.
        #
        # [url]            the Woodpecker server URL (+WOODPECKER_URL+)
        # [api_token]      the Woodpecker API token (+WOODPECKER_API_TOKEN+)
        # [repo_owner]     the repository owner (+WOODPECKER_REPO_OWNER+)
        # [public_key]     the PEM public key config requests are signed with
        # [public_key_url] the URL to fetch that public key from, when +public_key+ is not given
        # [platforms]      the platforms to build, see Ci::PipelineConfig.new
        # [update_server]  the catalog URL the pipelines upload to
        def initialize(url: ENV["WOODPECKER_URL"],
                       api_token: ENV["WOODPECKER_API_TOKEN"],
                       repo_owner: ENV["WOODPECKER_REPO_OWNER"],
                       public_key: nil,
                       public_key_url: nil,
                       platforms: {},
                       update_server: nil)
          @url            = url.presence
          @api_token      = api_token.presence
          @repo_owner     = repo_owner.presence
          @public_key     = public_key.presence
          @public_key_url = public_key_url.presence
          @update_server  = update_server.presence
          @config         = PipelineConfig.new(platforms: platforms || {})
        end

        # Returns a copy with the same platforms and the settings in
        # +overrides+ (+url+, +api_token+, +repo_owner+, +public_key+,
        # +public_key_url+, +update_server+) replacing these.
        def with(**overrides)
          current = { url: @url, api_token: @api_token, repo_owner: @repo_owner, public_key: @public_key,
                      public_key_url: @public_key_url, update_server: @update_server }
          self.class.new(**current.merge(overrides)).tap { |copy| copy.instance_variable_set(:@config, @config) }
        end

        # Returns the display name, <tt>"Woodpecker"</tt>.
        def name = "Woodpecker"

        # Returns what the admin may see of the configuration, as
        # <tt>[label, value]</tt> pairs; the token and the key only as set or not.
        def settings
          signature = if @public_key then "public key in the configuration"
          elsif @public_key_url then "public key fetched from #{@public_key_url}"
          else "not set: every config request is refused"
          end
          [ [ "Server", @url || "not set (WOODPECKER_URL)" ], [ "Repo owner", @repo_owner || "not set" ],
            [ "API token", @api_token ? "set" : "not set (WOODPECKER_API_TOKEN)" ], [ "Config signature", signature ] ]
        end

        # Returns +true+ when both the server URL and the API token are set.
        def configured? = @url.present? && @api_token.present?

        # Returns the configured platforms (see Ci::PipelineConfig#platforms).
        def platforms = @config.platforms

        # Returns the release file kinds the pipeline of +platform+ (its variant
        # +app+) builds, or +nil+ (see Ci::PipelineConfig#built_kinds).
        def built_kinds(platform, app: nil) = @config.built_kinds(platform, app: app)

        # Asks the Woodpecker server who the API token belongs to, with short
        # timeouts (3 s to connect, 5 s to answer), for the SysInfo page.
        # Returns a Ci::Ping; never raises. Without a URL or an API token it asks
        # nothing and answers not ok; a URL that is no HTTP address is not ok either.
        def ping
          return Ping.new(ok: false, detail: "not configured: the URL or the API token is missing", ms: 0) unless configured?

          started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
          user = Client.new(url: @url, token: @api_token, open_timeout: 3, read_timeout: 5).current_user
          Ping.new(ok: true, detail: "answers as #{user.to_h['login'] || user.to_h['username'] || 'the token user'}",
                       ms: Ping.since(started))
        rescue Error, ArgumentError => e
          begun = started #: Float
          Ping.new(ok: false, detail: e.message.truncate(160), ms: Ping.since(begun))
        end

        # Returns the memoized Ci::Woodpecker::Client for the configured URL and token.
        def client
          @client ||= Client.new(url: @url, token: @api_token)
        end

        # Returns every repository the API token can see, as an Array of Ci::Repo.
        # Raises Ci::ConnectionError or Ci::ApiError.
        def repos
          remotes = Array(client.list_repos) #: Array[Hash[String, untyped]]
          remotes.map { |remote| to_repo(remote) }
        end

        # Returns the Ci::Repo of +repo_id+ (the Woodpecker repository id). Raises Ci::ApiError when it is not found.
        def repo(repo_id)
          to_repo(client.get_repo(repo_id))
        end

        # Enables CI for the repository +repo_id+ on the server. Returns +nil+. Raises Ci::ApiError.
        def activate_repo(repo_id)
          client.activate_repo(repo_id)
          nil
        end

        # Enables CI for the SCM repository +scm_repo_id+ that is new to
        # Woodpecker. Returns its Ci::Repo. Raises Ci::ApiError.
        def activate_scm_repo(scm_repo_id)
          to_repo(client.activate_scm_repo(scm_repo_id))
        end

        # Disables CI for the repository +repo_id+ on the server. Returns +nil+. Raises Ci::ApiError.
        def deactivate_repo(repo_id)
          client.deactivate_repo(repo_id)
          nil
        end

        # Returns one page (25 runs, newest first) of the pipeline runs of +repo_id+ as an Array of Ci::Run.
        def runs(repo_id, page: 1)
          remotes = Array(client.list_pipelines(repo_id, page: page)) #: Array[Hash[String, untyped]]
          remotes.map { |run| to_run(run) }
        end

        # Returns the Ci::Run numbered +number+ of +repo_id+, or the latest run when
        # +number+ is <tt>"latest"</tt>; +nil+ when there is no latest run. Raises
        # Ci::ApiError when the run is not found.
        def run(repo_id, number)
          remote = if number.to_s == "latest"
            client.latest_pipeline(repo_id)
          else
            client.get_pipeline(repo_id, number)
          end
          remote && to_run(remote)
        end

        # Starts a pipeline of +repo_id+ on +branch+ (+main+ when +nil+). Returns the new Ci::Run.
        def trigger(repo_id, branch: "main")
          to_run(client.trigger_pipeline(repo_id, branch: branch || "main"))
        end

        # Returns the names of the secrets of +repo_id+ as an Array of Strings.
        def secret_names(repo_id)
          secrets = Array(client.list_secrets(repo_id)) #: Array[Hash[String, untyped]]
          secrets.map { |secret| secret["name"] }
        end

        # Creates or updates the secret +name+ of +repo_id+ with +value+. A new secret is
        # available to the SECRET_EVENTS events. Returns +nil+.
        def secret_set(repo_id, name:, value:)
          if secret_names(repo_id).include?(name)
            client.update_secret(repo_id, name, value: value)
          else
            client.create_secret(repo_id, name: name, value: value, events: SECRET_EVENTS)
          end
          nil
        end

        # Deletes the secret +name+ of +repo_id+. Returns +nil+. Raises Ci::ApiError when it does not exist.
        def secret_delete(repo_id, name)
          client.delete_secret(repo_id, name)
          nil
        end

        # Returns +true+ when the config extension +request+ carries a valid signature of the configured public key.
        def verify_config_request(request)
          SignatureVerifier.new(request, public_key: @public_key, public_key_url: @public_key_url).valid?
        end

        # Finds the marker among the repository's configs in a config request.
        #
        # [params] the request parameters: +configuration+ (or +configs+), an Array of
        #          Hashes with the config file's +name+ and +data+, and +repo+ with its +name+
        #
        # Returns +nil+ when no config is a YAML mapping with a +platform+ key.
        # Otherwise returns a Hash with +platform+, +name+ (the marker's, else the
        # repository's), +options+ (the marker's other keys, when any) and +others+
        # (the remaining configs as +name+/+data+ Hashes, when any).
        def config_marker(params)
          configs = params[:configuration].presence || params[:configs].presence || []
          configs = Array(configs) #: Array[untyped]
          configs.each_with_index do |config, index|
            parsed = parse_marker(config[:data].to_s)
            next unless parsed

            marker = { platform: parsed["platform"].to_s,
                       name:     parsed["name"].presence || params.dig(:repo, :name).to_s }
            options = parsed.except("platform", "name")
            marker[:options] = options if options.any?
            others = configs.reject.with_index { |_, other| other == index }
                            .map { |other| { name: other[:name].to_s, data: other[:data].to_s } }
            marker[:others] = others if others.any?
            return marker
          end
          nil
        end

        # Renders the pipeline of +platform+. Returns the YAML String or +nil+ (see Ci::PipelineConfig#render).
        def pipeline_config(platform:, name:, update_server:, options: {})
          @config.render(platform: platform, name: name, update_server: update_server, options: options)
        end

        # Returns the body of the config response: the generated +config+ named after
        # +platform+, followed by the repository's +others+ configs unchanged.
        def config_response(platform:, config:, others: [])
          { configs: [ { name: platform, data: config } ] + others }
        end

        private

        def parse_marker(data)
          parsed = begin
            YAML.safe_load(data)
          rescue Psych::Exception
            nil
          end
          parsed if parsed.is_a?(Hash) && parsed.key?("platform")
        end

        def to_repo(remote)
          return nil if remote.nil?

          Repo.new(id: remote["id"], name: remote["name"], owner: remote["owner"],
                   active: remote["active"], raw: remote)
        end

        def to_run(remote)
          return nil if remote.nil?

          Run.new(
            number:     remote["number"],
            status:     remote["status"],
            branch:     remote["branch"],
            message:    remote["message"],
            created_at: remote["created"] ? Time.zone.at(remote["created"]) : nil,
            url:        remote["forge_url"] || remote["link_url"],
            commit:     remote["commit"],
            event:      remote["event"],
            ref:        remote["ref"],
            raw:        remote
          )
        end
      end
    end
  end
end
