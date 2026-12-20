module WarpEngine
  module Ci
    # The GitLab CI provider: Ci::Gitlab::Adapter, its API client, the webhook
    # secret check and the pipeline renderer with the bundled
    # <tt>platforms/<platform>/pipeline.yaml.erb</tt> templates.
    module Gitlab
      # The CI adapter for GitLab CI. It talks to the GitLab REST API (v4) through a
      # Ci::Gitlab::Client, accepts config requests carrying the webhook secret
      # (Ci::Gitlab::SignatureVerifier) and renders pipelines with
      # Ci::Gitlab::PipelineConfig. A GitLab project counts as a repository and its
      # CI/CD variables as secrets.
      class Adapter
        # The GitLab URL and the catalog URL the generated pipelines upload to (each +nil+ when unset).
        attr_reader :url, :update_server

        # Creates the adapter. Blank values count as unset.
        #
        # [url]            the GitLab URL (+GITLAB_URL+)
        # [api_token]      the GitLab API token (+GITLAB_API_TOKEN+)
        # [webhook_secret] the secret config requests must carry (+GITLAB_WEBHOOK_SECRET+)
        # [platforms]      the platforms to build, see Ci::PipelineConfig.new
        # [update_server]  the catalog URL the pipelines upload to
        def initialize(url: ENV["GITLAB_URL"],
                       api_token: ENV["GITLAB_API_TOKEN"],
                       webhook_secret: ENV["GITLAB_WEBHOOK_SECRET"],
                       platforms: {},
                       update_server: nil)
          @url            = url.presence
          @api_token      = api_token.presence
          @webhook_secret = webhook_secret.presence
          @update_server  = update_server.presence
          @config         = PipelineConfig.new(platforms: platforms || {})
        end

        # Returns the display name, <tt>"GitLab"</tt>.
        def name = "GitLab"

        # Returns what the admin may see of the configuration, as
        # <tt>[label, value]</tt> pairs; the token and the secret only as set or not.
        def settings
          [ [ "Server", @url || "not set (GITLAB_URL)" ], [ "API token", @api_token ? "set" : "not set (GITLAB_API_TOKEN)" ],
            [ "Webhook secret", @webhook_secret ? "set" : "not set: every config request is refused" ] ]
        end

        # Returns +true+ when both the server URL and the API token are set.
        def configured? = @url.present? && @api_token.present?

        # Returns the configured platforms (see Ci::PipelineConfig#platforms).
        def platforms = @config.platforms

        # Returns the release file kinds the pipeline of +platform+ (its variant
        # +app+) builds, or +nil+ (see Ci::PipelineConfig#built_kinds).
        def built_kinds(platform, app: nil) = @config.built_kinds(platform, app: app)

        # Asks the GitLab server who the API token belongs to, with short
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

        # Returns the memoized Ci::Gitlab::Client for the configured URL and token.
        def client
          @client ||= Client.new(url: @url, token: @api_token)
        end

        # Returns every repository the API token can see, as an Array of Ci::Repo.
        # Raises Ci::ConnectionError or Ci::ApiError.
        def repos
          remotes = Array(client.list_repos) #: Array[Hash[String, untyped]]
          remotes.map { |remote| to_repo(remote) }
        end

        # Returns the Ci::Repo of +project_id+ (the GitLab project id). Raises Ci::ApiError when it is not found.
        def repo(project_id)
          to_repo(client.get_repo(project_id))
        end

        # Returns the Ci::Repo of the SCM project +project_id+: on GitLab the
        # SCM is the CI, so a new project needs no activation.
        def activate_scm_repo(project_id) = repo(project_id)

        # Does nothing on GitLab, where CI needs no activation. Returns +nil+.
        def activate_repo(project_id)
          client.activate_repo(project_id)
          nil
        end

        # Does nothing on GitLab, where CI needs no activation. Returns +nil+.
        def deactivate_repo(project_id)
          client.deactivate_repo(project_id)
          nil
        end

        # Returns one page (25 runs, newest first) of the pipeline runs of +project_id+ as an Array of Ci::Run.
        def runs(project_id, page: 1)
          remotes = Array(client.list_pipelines(project_id, page: page)) #: Array[Hash[String, untyped]]
          remotes.map { |run| to_run(run) }
        end

        # Returns the Ci::Run numbered +number+ of +project_id+, or the latest run when
        # +number+ is <tt>"latest"</tt>; +nil+ when there is no latest run. Raises
        # Ci::ApiError when the run is not found.
        def run(project_id, number)
          remote = if number.to_s == "latest"
            client.latest_pipeline(project_id)
          else
            client.get_pipeline(project_id, number)
          end
          remote && to_run(remote)
        end

        # Starts a pipeline of +project_id+ on +branch+ (+main+ when +nil+). Returns the new Ci::Run.
        def trigger(project_id, branch: "main")
          to_run(client.trigger_pipeline(project_id, branch: branch || "main"))
        end

        # Returns the names of the secrets of +project_id+ as an Array of Strings: the
        # project's CI/CD variable keys.
        def secret_names(project_id)
          secrets = Array(client.list_secrets(project_id)) #: Array[Hash[String, untyped]]
          secrets.map { |var| var["key"] }
        end

        # Creates or updates the CI/CD variable +name+ of +project_id+ with +value+ (a new
        # one is masked and unprotected). Returns +nil+.
        def secret_set(project_id, name:, value:)
          if secret_names(project_id).include?(name)
            client.update_secret(project_id, name, value: value)
          else
            client.create_secret(project_id, name: name, value: value)
          end
          nil
        end

        # Deletes the secret +name+ of +project_id+. Returns +nil+. Raises Ci::ApiError when it does not exist.
        def secret_delete(project_id, name)
          client.delete_secret(project_id, name)
          nil
        end

        # Returns +true+ when the config +request+ carries the configured webhook secret in <tt>X-Gitlab-Token</tt>.
        def verify_config_request(request)
          SignatureVerifier.new(request, webhook_secret: @webhook_secret).valid?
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

          namespace = remote.dig("namespace", "path") || remote.dig("namespace", "name")
          Repo.new(id: remote["id"], name: remote["path"] || remote["name"],
                   owner: namespace, active: true, raw: remote)
        end

        def to_run(remote)
          return nil if remote.nil?

          created = remote["created_at"] ? Time.zone.parse(remote["created_at"]) : nil
          Run.new(
            number:     remote["id"],
            status:     remote["status"],
            branch:     remote["ref"],
            message:    nil,
            created_at: created,
            url:        remote["web_url"],
            commit:     remote["sha"],
            event:      remote["source"],
            ref:        remote["tag"] ? "refs/tags/#{remote['ref']}" : "refs/heads/#{remote['ref']}",
            raw:        remote
          )
        end
      end
    end
  end
end
