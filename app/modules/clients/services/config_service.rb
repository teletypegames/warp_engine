module WarpEngine
  module Clients
    # Serves the store engines of WarpEngine::Clients for this catalog: the
    # release a machine runs, the store config it installs with, and the
    # installer that puts both on the machine. What the host set on its
    # WarpEngine::Clients::Config wins; the rest is worked out from the catalog.
    class ConfigService
      # The release a store engine runs: the catalog +software+ name, the
      # +version+, the +path+ of its archive (relative to the file container,
      # as served under <tt>/file/</tt>) and its +size+ in bytes (+nil+ when
      # the storage does not keep the file on this machine).
      class Target < ::Data.define(:software, :version, :path, :size); end

      # The template of the installer #installer renders.
      INSTALLER = File.expand_path("../lib/install.sh.erb", __dir__.to_s)

      # Returns the Target the machines of +client+ run: the pinned version of
      # the WarpEngine::Clients::Config, or else the newest stable release of the
      # store engine's software that has its archive. Raises
      # ActiveRecord::RecordNotFound when +client+ is not a store engine or
      # there is no such release.
      def release(client:)
        definition = client_definition(client)
        record = ConfigRepository.for_client(definition.key)
        software = Catalog::SoftwareRepository.find_kept_by_name!(record.software_name.presence || definition.software)
        found = pick_release(software, record.pinned_version.presence)
        asset = found&.release_assets&.find { |a| a.kind == "package" }
        raise ActiveRecord::RecordNotFound, "#{software.name} has no release to run" if found.nil? || asset.nil?

        path = asset.path.to_s.delete_prefix("#{WarpEngine.config.file_container_path.to_s.chomp("/")}/")
        Target.new(software: software.name, version: found.version, path: path, size: size_of(path))
      end

      # Returns the store config of +client+ as a Hash: its template with this
      # catalog's +base_url+, the store's name, id, folders and logo, what it
      # lists (<tt>catalog.audience</tt> +clients+, and the store's own
      # <tt>catalog.allow</tt>/<tt>catalog.deny</tt> <tt>tag:value</tt> lists
      # when the WarpEngine::Clients::Config names any: the engine passes them
      # to the catalog without reading them; <tt>catalog.statuses</tt>, the
      # statuses the rule lets through, only while the catalog has a +status+
      # tag, for engines before WECP api 12),
      # the platforms the engine has (a platform's +core+, where the template
      # has one, is the libretro core the platform declares, the one its web
      # runtime loads too), and <tt>store.api.release</tt> set to
      # +release_path+ so the engine updates itself. Raises
      # ActiveRecord::RecordNotFound when +client+ is not a store engine.
      def config(client:, base_url:, release_path:)
        definition = client_definition(client)
        record = ConfigRepository.for_client(definition.key)
        base_url = base_url.to_s.chomp("/")
        name = record.name.presence || default_name(base_url)
        key = record.store_key.presence || default_key(base_url)
        definition.config_template.tap do |config|
          config["store"].merge!("id" => key, "name" => name, "base_url" => base_url)
          config["store"]["api"]["release"] = release_path
          config["paths"]["subfolder"] = record.subfolder.presence || key
          config["emulationstation"]["folder_name"] = name if config.key?("emulationstation")
          apply_listing(config["catalog"], WarpEngine.config.client_rules[definition.key])
          config["platforms"].select! { |platform, _| Platform.exists?(platform) }
          apply_cores(config["platforms"])
          apply_logo(config, Array(record.logo_urls))
        end
      end

      # Returns the installer of +client+, a shell script: it downloads the
      # engine archive of the Target from +archive_url+, unpacks it and runs
      # the engine's own <tt>install.sh</tt> with the store config at
      # +config_url+. +install_url+ is where the script itself is served, for
      # its usage line. Raises ActiveRecord::RecordNotFound as #release does.
      def installer(client:, base_url:, install_url:, config_url:, archive_url:)
        definition = client_definition(client)
        found = release(client: client)
        name = ConfigRepository.for_client(definition.key).name.presence || default_name(base_url.to_s.chomp("/"))
        ERB.new(File.read(INSTALLER), trim_mode: "-").result_with_hash(
          name: name, label: definition.label, release: found,
          install_url: install_url, config_url: config_url, archive_url: archive_url
        )
      end

      private

      def apply_listing(catalog, own)
        catalog["audience"] = Catalog::Audiences::CLIENTS
        catalog["allow"] = own ? own.allow.dup : []
        catalog["deny"] = own ? own.deny.dup : []
        status = Catalog::Tags.find(Catalog::Tags::STATUS)
        rule = own || Catalog::Audiences.rule(Catalog::Audiences::CLIENTS)
        if status
          catalog["statuses"] = status.value_keys.select { |key| rule.admits_value?(Catalog::Tags::STATUS, key) }
        else
          catalog.delete("statuses")
        end
      end

      def apply_cores(platforms)
        platforms.each do |name, spec|
          next unless spec.key?("core")

          core = Platform.find!(name).libretro
          spec["core"] = core ? { "file" => core.file, "name" => core.name } : nil
        end
      end

      def client_definition(client)
        Clients.find(client) || raise(ActiveRecord::RecordNotFound, "#{client} is not a store engine")
      end

      def pick_release(software, pinned)
        releases = software.releases.includes(:release_assets).to_a
        return releases.find { |r| r.version == pinned } if pinned

        Catalog::ReleaseChannel.latest(releases.select { |r| r.release_assets.any? { |a| a.kind == "package" } })
      end

      def size_of(path)
        location = WarpEngine.storage.locate(path)
        return nil unless location.file?

        file = location.path #: String
        File.file?(file) ? File.size(file) : nil
      end

      def default_name(base_url)
        name = WarpEngine.config.store_name.to_s.strip
        name.empty? ? URI(base_url).host.to_s : name
      end

      def default_key(base_url)
        URI(base_url).host.to_s.split(".").reject { |part| part == "www" }.first.to_s
                     .downcase.gsub(/[^a-z0-9]+/, "-").delete_prefix("-").delete_suffix("-").presence || "store"
      end

      def apply_logo(config, urls)
        return if urls.empty?

        config.dig("emulationstation", "menu")&.store("logo", urls)
        config["playlist"]["icon"] = urls.find { |url| url.downcase.end_with?(".png") } || urls.first if config.key?("playlist")
      end
    end
  end
end
