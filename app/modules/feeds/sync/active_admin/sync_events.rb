ActiveAdmin.register WarpEngine::Feeds::Sync::Event, as: "Sync Event" do
  actions :index, :show

  menu parent: WarpEngine::Admin::Menu.parent(:feeds), label: proc { WarpEngine::Admin.t("sync_events.menu") }, if: -> { WarpEngine::Feeds::Sync.config.events? && authorized?(:read, WarpEngine::Feeds::Sync::Event) }

  config.sort_order = "created_at_desc"
  config.batch_actions = false

  scope :all, default: true
  scope(:outbound) { |scope| scope.where(direction: "outbound") }
  scope(:inbound)  { |scope| scope.where(direction: "inbound") }
  scope(:failed)   { |scope| scope.where(status: "failed") }

  index do
    id_column
    column :created_at
    column :direction
    column(WarpEngine::Admin.t("common.peer")) { |event| event.sync_peer ? link_to(event.sync_peer.label, admin_sync_peer_path(event.sync_peer)) : event.token_prefix && code("#{event.token_prefix}…") }
    column(WarpEngine::Admin.t("common.software")) { |event| event.software ? link_to(event.software_name, admin_software_path(event.software)) : event.software_name }
    column :version
    column(WarpEngine::Admin.t("common.status")) { |event| status_tag event.status, class: event.succeeded? ? "yes" : (event.failed? ? "no" : nil) }
    column :step
    column(WarpEngine::Admin.t("common.code"), &:http_status) # steep:ignore BlockTypeMismatch
    column(:message) { |event| event.message.to_s.truncate(80) }
    actions
  end

  filter :sync_peer, as: :select, collection: -> { WarpEngine::Feeds::Sync::PeerRepository.by_label.map { |peer| [ peer.label, peer.id ] } }
  filter :software, as: :select, collection: -> { WarpEngine::Catalog::SoftwareRepository.by_name.map { |software| [ software.name, software.id ] } }
  filter :direction, as: :select, collection: WarpEngine::Feeds::Sync::Event::DIRECTIONS
  filter :status, as: :select, collection: WarpEngine::Feeds::Sync::Event::STATUSES
  filter :software_name_cont, label: proc { WarpEngine::Admin.t("sync_events.software_name") }
  filter :created_at

  controller do
    def scoped_collection # steep:ignore UndeclaredMethodDefinition
      super.includes(:sync_peer, :software) # steep:ignore FallbackAny
    end
  end
end
