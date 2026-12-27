module WarpEngine
  class Access
    # The engine's part of the permission catalogue: the resources of the Admin
    # API (WarpEngine::Admin::Api::Registry) and the admin pages without one, in
    # groups. +meta+ and +sync_pairings+ are left out: they only ever answer for
    # the caller itself.
    #
    # An answer with a secret in it is never +read+: +read_credentials+,
    # +issue_token+ and +rotate+ are actions of their own.
    module Permissions
      # The resources that belong to a software (a rule may say <tt>own: true</tt>), with their group.
      OWNED = {
        softwares:       :catalog,
        releases:        :catalog,
        release_assets:  :catalog,
        links:           :catalog,
        sources:         :catalog,
        software_images: :catalog,
        extras:          :catalog,
        store_updates:   :catalog,
        ci_repositories: :platform,
        feeds:           :feeds
      }.freeze

      # The other resources, with their group.
      SHARED = {
        images:             :catalog,
        forks:              :catalog,
        platform_links:     :catalog,
        audiences:          :catalog,
        downloads:          :catalog,
        runtimes:           :platform,
        client_configs:     :platform,
        blocked_domains:    :feeds,
        sync_peers:         :feeds,
        sync_events:        :feeds,
        ap_actors:          :feeds,
        ap_notes:           :feeds,
        ap_deliveries:      :feeds,
        ap_blocked_domains: :feeds,
        ap_remote_follows:  :feeds,
        ap_remote_releases: :feeds,
        application_tokens: :access,
        device_grants:      :access,
        role_assignments:   :access,
        files:              :system,
        local_providers:    :system,
        local_tasks:        :system,
        sys_info:           :system
      }.freeze

      # The actions a resource has besides WarpEngine::Access::Permission::BASE_ACTIONS.
      ACTIONS = {
        softwares:          %i[assign_owner],
        ci_repositories:    %i[trigger sync],
        feeds:              %i[publish retry],
        forks:              %i[moderate],
        sync_peers:         %i[push issue_token pair],
        ap_deliveries:      %i[retry],
        application_tokens: %i[rotate],
        local_providers:    %i[read_credentials]
      }.freeze

      # The model an ActiveAdmin page of the engine is for, by resource.
      MODELS = {
        softwares:          "WarpEngine::Catalog::Software",
        releases:           "WarpEngine::Catalog::Release",
        release_assets:     "WarpEngine::Catalog::ReleaseAsset",
        links:              "WarpEngine::Catalog::SoftwareLink",
        sources:            "WarpEngine::Catalog::SoftwareSource",
        software_images:    "WarpEngine::Catalog::SoftwareImage",
        platform_links:     "WarpEngine::Catalog::PlatformLink",
        downloads:          "WarpEngine::Catalog::Download",
        ci_repositories:    "WarpEngine::Ci::Repository",
        client_configs:     "WarpEngine::Clients::Config",
        runtimes:           "WarpEngine::Platform::RuntimeVersion",
        forks:              "WarpEngine::Feeds::Forks::SoftwareFork",
        sync_peers:         "WarpEngine::Feeds::Sync::Peer",
        sync_events:        "WarpEngine::Feeds::Sync::Event",
        application_tokens: "WarpEngine::Access::ApplicationToken",
        device_grants:      "WarpEngine::Access::DeviceGrant",
        role_assignments:   "WarpEngine::Access::RoleAssignment"
      }.freeze

      # The ActiveAdmin page of the engine that shows a resource, by resource.
      PAGES = { softwares: "Tags", store_updates: "Store Updates", sync_peers: "Sync Runner", files: "Files", sys_info: "SysInfo" }.freeze

      # Returns a new Hash of every engine resource, name to WarpEngine::Access::Permission.
      def self.all
        OWNED.merge(SHARED).to_h do |name, group|
          permission = Permission.build(name, group: group, actions: ACTIONS[name] || Permission::BASE_ACTIONS, owned: OWNED.key?(name),
                                              model: MODELS[name], page: PAGES[name])
          [ name, permission ] #: [Symbol, Permission]
        end
      end
    end
  end
end
