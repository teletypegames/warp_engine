ActiveAdmin.register WarpEngine::Feeds::Sync::Peer, as: "Sync Peer" do
  actions :index, :show, :new, :create, :edit, :update, :destroy
  permit_params :label, :transport, :secret, :outbound_enabled, :inbound_enabled, transport_options: {}, allowed_channels: []

  menu parent: WarpEngine::Admin::Menu.parent(:feeds), label: proc { WarpEngine::Admin.t("sync_peers.menu") }

  config.sort_order = "label_asc"
  config.batch_actions = false

  scope :all, default: true
  scope(:outbound) { |scope| scope.where(outbound_enabled: true) }
  scope(:inbound)  { |scope| scope.where(inbound_enabled: true) }

  index do
    id_column
    column :label
    column(:transport) { |peer| peer.transport_class&.label || peer.transport }
    column(WarpEngine::Admin.t("sync_peers.target")) { |peer| code peer.target }
    column(WarpEngine::Admin.t("sync_peers.channels")) { |peer| peer.channels.join(", ").presence || WarpEngine::Admin.t("sync_peers.all_allowed") }
    column(WarpEngine::Admin.t("sync_peers.outbound")) { |peer| status_tag(peer.outbound_enabled ? "on" : "off", class: peer.outbound_enabled ? "yes" : "no") }
    column(WarpEngine::Admin.t("sync_peers.inbound")) { |peer| status_tag(peer.inbound_enabled && peer.inbound_token_id ? "on" : "off", class: peer.inbound_enabled && peer.inbound_token_id ? "yes" : "no") }
    column :last_synced_at
    column(:last_error) { |peer| peer.last_error.to_s.truncate(80) }
    actions
  end

  filter :label_cont, label: proc { WarpEngine::Admin.t("sync_peers.label") }
  filter :transport, as: :select, collection: -> { WarpEngine::Feeds::Sync::Transports.keys }
  filter :outbound_enabled
  filter :inbound_enabled
  filter :last_synced_at

  form do |form|
    form.semantic_errors(*form.object.errors.attribute_names)
    current = form.object.transport.presence || "http"
    form.inputs WarpEngine::Admin.t("common.peer") do
      form.input :label
      form.input :outbound_enabled, label: WarpEngine::Admin.t("sync_peers.outbound_enabled"),
                                 hint: WarpEngine::Feeds::Sync.outbound? ? nil : WarpEngine::Admin.t("sync_peers.outbound_off")
      form.input :allowed_channels, as: :check_boxes, label: WarpEngine::Admin.t("sync_peers.channels_label"), collection: WarpEngine::Catalog::ReleaseChannel::ALL,
                                 hint: WarpEngine::Admin.t("sync_peers.channels_hint", channels: Array(WarpEngine::Feeds::Sync.config.outbound.allowed_channels).join(", "))
      form.input :inbound_enabled, label: WarpEngine::Admin.t("sync_peers.inbound_enabled"),
                                hint: [ WarpEngine::Admin.t("sync_peers.inbound_hint"), (WarpEngine::Admin.t("sync_peers.inbound_off") unless WarpEngine::Feeds::Sync.inbound?) ].compact.join(" ")
      form.input :transport, as: :select, include_blank: false,
                          collection: WarpEngine::Feeds::Sync::Transports.classes.map { |klass| [ klass.label, klass.key ] },
                          input_html: { "data-we-transport-select": true }
    end
    WarpEngine::Feeds::Sync::Transports.classes.each do |klass|
      next if klass.options.empty?

      form.inputs WarpEngine::Admin.t("sync_peers.how_to_reach", transport: klass.label), class: "inputs we-transport", "data-we-transport": klass.key,
                                                  style: (klass.key == current ? nil : "display:none") do
        klass.options.each do |option|
          if option.secret
            form.input :secret, as: option.type == :text ? :text : :password, label: WarpEngine::Admin.t("transports.#{klass.key}.#{option.name}", default: option.label), required: form.object.new_record? && option.required,
                             hint: WarpEngine::Admin.t("sync_peers.keep_secret", hint: WarpEngine::Admin.t("transports.#{klass.key}.#{option.name}_hint", default: option.hint.to_s)),
                             input_html: { name: "sync_peer[secret]", id: "sync_peer_secret_#{klass.key}", disabled: klass.key != current,
                                           value: "", rows: 4 }
          else
            form.input :"transport_option_#{option.name}", label: WarpEngine::Admin.t("transports.#{klass.key}.#{option.name}", default: option.label), required: option.required,
                                                         hint: option.hint && WarpEngine::Admin.t("transports.#{klass.key}.#{option.name}_hint", default: option.hint),
                                                         as: option.type == :boolean ? :boolean : :string,
                                                         input_html: { name: "sync_peer[transport_options][#{option.name}]",
                                                                       id: "sync_peer_transport_options_#{klass.key}_#{option.name}",
                                                                       disabled: klass.key != current }
          end
        end
      end
    end
    form.actions
  end

  action_item :check, only: :show do
    link_to WarpEngine::Admin.t("sync_peers.check"), check_admin_sync_peer_path(resource), method: :post if resource.outbound_enabled && authorized?(:check, resource)
  end

  action_item :push_latest, only: :show do
    if WarpEngine::Feeds::Sync.outbound? && resource.outbound_enabled && authorized?(:push, resource)
      link_to WarpEngine::Admin.t("sync_peers.push_latest"), push_admin_sync_peer_path(resource), method: :post,
              data: { confirm: WarpEngine::Admin.t("sync_peers.push_latest_confirm", peer: resource.label) }
    end
  end

  action_item :full_sync, only: :show do
    if WarpEngine::Feeds::Sync.outbound? && resource.outbound_enabled && authorized?(:push, resource)
      link_to WarpEngine::Admin.t("sync_peers.full_sync"), push_admin_sync_peer_path(resource, all: 1), method: :post,
              data: { confirm: WarpEngine::Admin.t("sync_peers.full_sync_confirm", peer: resource.label) }
    end
  end

  action_item :runner, only: :show do
    if resource.outbound_enabled
      link_to WarpEngine::Admin.t("sync_peers.runner"), admin_sync_runner_path(peer_ids: [ resource.id ], mode: "latest", filtered: "1", skip_existing: "1",
                                                    channels: WarpEngine::Feeds::Sync.config.outbound.allowed_channels)
    end
  end

  action_item :inbound_token, only: :show do
    if resource.inbound_enabled && authorized?(:issue_inbound_token, resource)
      link_to resource.inbound_token_id ? WarpEngine::Admin.t("sync_peers.new_inbound_token") : WarpEngine::Admin.t("sync_peers.inbound_token_button"), issue_inbound_token_admin_sync_peer_path(resource),
              method: :post, data: { confirm: resource.inbound_token_id ? WarpEngine::Admin.t("sync_peers.inbound_token_confirm", peer: resource.label) : nil }
    end
  end

  member_action :check, method: :post do
    result = WarpEngine::Feeds::Sync::SyncService.new.check(resource)
    version = result.version ? " (WarpEngine #{result.version})" : ""
    flash_key = result.ok ? :notice : :alert
    redirect_to resource_path(resource), flash_key => "#{resource.label}: #{result.message}#{version}."
  end

  member_action :push, method: :post do
    all = params[:all].present?
    WarpEngine::Feeds::Sync::PeerService.new.queue_push(resource, all: all)
    redirect_to resource_path(resource), notice: WarpEngine::Admin.t(all ? "sync_peers.full_sync_queued" : "sync_peers.latest_queued", peer: resource.label)
  end

  member_action :issue_inbound_token, method: :post do
    token = resource.issue_inbound_token!
    session[:warp_engine_plain_token] = token.plain_token
    redirect_to resource_path(resource), notice: WarpEngine::Admin.t("sync_peers.inbound_issued", peer: resource.label)
  end

  show do
    if (plain = controller.instance_variable_get(:@plain_token))
      panel WarpEngine::Admin.t("sync_peers.shown_once"), class: "we-panel-warn" do
        pre plain, class: "we-secret"
      end
    end
    columns do
      column do
        panel WarpEngine::Admin.t("sync_peers.outbound_panel") do
          attributes_table_for resource do
            row(WarpEngine::Admin.t("sync_peers.pushes")) { |peer| status_tag(peer.outbound_enabled ? "on" : "off", class: peer.outbound_enabled ? "yes" : "no") }
            row(:transport) { |peer| peer.transport_class&.label || peer.transport }
            row(WarpEngine::Admin.t("sync_peers.target")) { |peer| code peer.target }
            row(WarpEngine::Admin.t("sync_peers.secret")) { |peer| peer.secret_prefix ? code(WarpEngine::Admin.t("sync_peers.stored_encrypted", prefix: peer.secret_prefix)) : WarpEngine::Admin.t("common.none") }
            row :last_synced_at
            row :last_error
          end
        end
      end
      column do
        panel WarpEngine::Admin.t("sync_peers.inbound_panel") do
          attributes_table_for resource do
            row(WarpEngine::Admin.t("sync_peers.accepted")) { |peer| status_tag(peer.accepts_inbound? ? "yes" : "no", class: peer.accepts_inbound? ? "yes" : "no") }
            row(WarpEngine::Admin.t("sync_peers.inbound_token")) { |peer| peer.inbound_token ? code("#{peer.inbound_token.token_prefix}…") : WarpEngine::Admin.t("sync_peers.none_issued") }
            row(WarpEngine::Admin.t("sync_peers.last_used")) { |peer| peer.inbound_token&.last_used_at }
            row(WarpEngine::Admin.t("sync_peers.releases_from")) { |peer| peer.releases.kept.count }
          end
        end
      end
    end

    if WarpEngine::Feeds::Sync.config.events?
      panel WarpEngine::Admin.t("sync_peers.recent") do
        events = resource.sync_events.recent.includes(:software).limit(25)
        if events.any?
          table_for events do
            column(WarpEngine::Admin.t("common.when"), &:created_at) # steep:ignore BlockTypeMismatch
            column(WarpEngine::Admin.t("common.direction"), &:direction) # steep:ignore BlockTypeMismatch
            column(WarpEngine::Admin.t("common.software")) { |event| event.software ? link_to(event.software_name, admin_software_path(event.software)) : event.software_name }
            column(WarpEngine::Admin.t("common.version"), &:version) # steep:ignore BlockTypeMismatch
            column(WarpEngine::Admin.t("common.status")) { |event| status_tag event.status, class: event.succeeded? ? "yes" : (event.failed? ? "no" : nil) }
            column(WarpEngine::Admin.t("common.step"), &:step) # steep:ignore BlockTypeMismatch
            column(WarpEngine::Admin.t("common.code"), &:http_status) # steep:ignore BlockTypeMismatch
            column(WarpEngine::Admin.t("common.message")) { |event| event.message.to_s.truncate(120) }
          end
        else
          para WarpEngine::Admin.t("sync_peers.no_events"), class: "we-muted"
        end
      end
    end
  end

  controller do
    def scoped_collection # steep:ignore UndeclaredMethodDefinition
      super.kept # steep:ignore FallbackAny
    end

    def show # steep:ignore UndeclaredMethodDefinition
      @plain_token = session.delete(:warp_engine_plain_token) # steep:ignore NoMethod, UnknownInstanceVariable
      show! # steep:ignore NoMethod
    end

    def destroy # steep:ignore UndeclaredMethodDefinition
      WarpEngine::Feeds::Sync::PeerService.new.remove(resource) # steep:ignore NoMethod
      redirect_to collection_path, notice: WarpEngine::Admin.t("sync_peers.removed") # steep:ignore NoMethod
    end
  end
end
