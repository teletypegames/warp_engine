ActiveAdmin.register WarpEngine::Catalog::Software, as: "Software" do
  permit_params do
    [
      :name, :title, :author, :desc, :story,
      :license, :platform, :highlighted, :directory_name, :product, :sync_enabled, { disabled_kinds: [] }, { tags: {} }, # steep:ignore UnannotatedEmptyCollection
      :forks_allowed, :fork_of_engine, :fork_of_name, :fork_of_version, :fork_of_repo,
      { software_images_attributes: [ :id, :image_id, :is_default, :position, :file_upload, :_destroy ] },
      { links_attributes: [ :id, :label, :url, :carried_release_id, :_destroy ] },
      { source_attributes: [ :id, :url, :ref, :_destroy ] },
      { releases_attributes: [ :id, :version, :_destroy,
                               { release_assets_attributes: [ :id, :kind, :path, :_destroy ] } ] }
    ] + (allowed_to?(:assign_owner, :softwares) ? [ :owner_id ] : []) + WarpEngine::Feeds::AdditionalResource.permitted_params_for(:software)
  end

  menu parent: WarpEngine::Admin::Menu::ROOT, priority: 1, label: proc { WarpEngine::Admin.t("softwares.menu") }

  actions :all, except: [ :edit ]

  config.sort_order = "title_asc"

  tab_pages = [ :show, :update, *WarpEngine::Admin::SoftwareTabs.member_keys.map(&:to_sym) ]

  index do
    selectable_column
    id_column
    column :name do |sw|
      link_to sw.name, admin_software_path(sw)
    end
    column :title
    column :platform
    if WarpEngine::Catalog::Tags.any?
      column(:tags, sortable: false) do |sw|
        tags = sw.tags(builtin: true)
        chips = WarpEngine::Catalog::Tags.all.filter_map do |tag|
          value = tag.value(tags[tag.key])
          content_tag(:span, "#{tag.label(I18n.locale)}: #{value.badge_label(I18n.locale)}", class: "we-tag-chip", title: "#{tag.key}=#{value.key}") if value
        end
        safe_join(chips)
      end
    end
    column :highlighted
    column(:releases) { |sw| sw.releases.size }
    column(:image) do |sw|
      si = sw.software_images.detect(&:is_default?) || sw.software_images.first
      if si&.image && WarpEngine::Catalog::Images.available?(si.image)
        image_tag WarpEngine::Catalog::Images.url_for(si.image_id), style: "max-height:40px;max-width:80px;object-fit:contain;"
      end
    end
    column :created_at
    actions
  end

  filter :name
  filter :title
  filter :author
  filter :platform, as: :select, collection: WarpEngine::Platform.names
  WarpEngine::Catalog::Tags.all.each do |tag|
    filter WarpEngine::Catalog::Tags.scope_name(tag.key).to_sym, as: :select, label: proc { tag.label(I18n.locale) },
           collection: -> { tag.values.map { |value| [ value.label(I18n.locale), value.key ] } + [ [ WarpEngine::Admin.t("softwares.none"), WarpEngine::Catalog::Tags::NONE ] ] }
  end
  filter :highlighted

  sidebar :publish_to, only: tab_pages, priority: 0, if: -> { WarpEngine::Feeds.publishing.any? } do
    WarpEngine::Feeds.publishing.each do |feed|
      render "warp_engine/admin/software_publish", feed: feed, software: resource,
                                                   row: WarpEngine::Feeds::PublishingService.new.software_status(feed: feed, software: resource)
    end
  end

  sidebar :quick_links, only: tab_pages, priority: 1 do
    site_url = WarpEngine.config.site_url.to_s
    if site_url.present?
      catalog_url = "#{site_url.chomp('/')}/catalog/#{resource.name}"

      div class: "we-quick-link" do
        a href: catalog_url, target: "_blank" do
          text_node WarpEngine::Admin::Icons.svg(:globe)
          text_node WarpEngine::Admin.t("softwares.view_on_site")
        end
      end
    end

    if resource.ci_repository
      div class: "we-quick-link" do
        a href: admin_ci_repository_path(resource.ci_repository) do
          text_node WarpEngine::Admin::Icons.svg(:branch)
          text_node WarpEngine::Admin.t("softwares.ci_repository")
        end
      end
    end
  end

  sidebar :sync, only: :show, if: -> { WarpEngine::Feeds::Sync::PeerRepository.any_kept? } do
    lines = WarpEngine::Feeds::Sync::SyncService.new.status(resource)
    if lines.any?
      table_for lines do
        column(WarpEngine::Admin.t("common.peer")) { |line| link_to line.peer.label, admin_sync_peer_path(line.peer) }
        column(WarpEngine::Admin.t("softwares.dir")) { |line| line.direction == "outbound" ? WarpEngine::Admin.t("softwares.out") : WarpEngine::Admin.t("softwares.in") }
        column(WarpEngine::Admin.t("common.last")) do |line|
          if line.event
            span(status_tag(line.event.status, class: line.event.succeeded? ? "yes" : (line.event.failed? ? "no" : nil)))
            span "#{line.event.version} · #{line.event.created_at&.strftime('%m-%d %H:%M')}", class: "we-muted"
          else
            span WarpEngine::Admin.t("common.never"), class: "we-muted"
          end
        end
      end
      held = lines.find { |line| line.direction == "outbound" && line.reason }
      para WarpEngine::Admin.t("softwares.not_pushed", reason: held.reason), class: "we-muted" if held
      if WarpEngine::Feeds::Sync.outbound? && lines.any? { |line| line.direction == "outbound" }
        para link_to(WarpEngine::Admin.t("softwares.push_now"), admin_sync_runner_path(softwares: resource.name, mode: "latest", filtered: "1", skip_existing: "1",
                                                        channels: WarpEngine::Feeds::Sync.config.outbound.allowed_channels,
                                                        peer_ids: lines.select { |line| line.direction == "outbound" }.map { |line| line.peer.id }))
      end
    else
      para WarpEngine::Admin.t("softwares.no_peer"), class: "we-muted"
    end
    para link_to(WarpEngine::Admin.t("softwares.all_events", name: resource.name), admin_sync_events_path(q: { software_id_eq: resource.id })) if WarpEngine::Feeds::Sync.config.events?
  end

  sidebar :forks, only: :show, if: -> { resource.fork? || WarpEngine::Current.fork_count(resource).positive? || resource.forks.exists? } do
    para WarpEngine::Admin.t("softwares.fork_of", name: resource.fork_of_name, engine: resource.fork_of_engine) if resource.fork?
    forks = WarpEngine::Feeds::Forks::ForkService.new.forks(resource)
    para WarpEngine::Admin.t("softwares.listed_forks", count: forks.size)
    pending = resource.forks.where(status: "pending").count
    para link_to(WarpEngine::Admin.t("softwares.waiting", count: pending), admin_software_forks_path(q: { software_id_eq: resource.id, status_eq: "pending" })) if pending.positive?
    para link_to(WarpEngine::Admin.t("softwares.all_forks"), admin_software_forks_path(q: { software_id_eq: resource.id })) if resource.forks.exists?
  end

  sidebar :download_statistics, only: :releases do
    sw = resource
    stats = WarpEngine::Catalog::DownloadStatsService.new.for_software(sw)

    div style: "margin-bottom:12px;" do
      strong WarpEngine::Admin.t("common.total_downloads")
      span stats[:total].to_s, style: "font-size:18px;font-weight:bold;"
    end

    stats[:releases].each do |rel|
      div style: "margin-bottom:16px;" do
        h4 do
          text_node link_to("v#{rel[:version]}", admin_release_path(rel[:release_id]))
          span " (#{rel[:downloads]})", class: "we-muted"
        end
        if rel[:files].any?
          table_for rel[:files] do
            column(WarpEngine::Admin.t("common.file")) { |row| span row[:file_path].split("/").last, style: "font-family:monospace;font-size:11px;" }
            column(WarpEngine::Admin.t("common.dl")) { |row| row[:downloads] }
            column(WarpEngine::Admin.t("common.last")) { |row| row[:last_download_at]&.strftime("%m-%d") }
          end
        else
          para WarpEngine::Admin.t("softwares.no_downloads"), class: "we-muted"
        end
      end
    end
  end

  show title: proc { |sw| sw.title } do
    render "warp_engine/admin/software_tabs", software: resource, current: "show"

    active_admin_form_for [ :admin, resource ], url: admin_software_path(resource, tab: "show"), html: { method: :put, multipart: true } do |form|
      form.inputs WarpEngine::Admin.t("common.details") do
        form.input :name
        form.input :title
        form.input :author
        owner_class = WarpEngine.config.admin_api.owner_class_name&.safe_constantize
        if owner_class && allowed_to?(:assign_owner, :softwares, software: resource)
          form.input :owner_id, as: :select, label: WarpEngine::Admin.t("common.owner"), include_blank: WarpEngine::Admin.t("softwares.nobody"),
                             collection: owner_class.all.map { |person| [ person.try(:email) || person.try(:name) || "##{person.id}", person.id ] },
                             hint: WarpEngine::Admin.t("softwares.owner_hint")
        end
        form.input :platform, as: :select, collection: WarpEngine::Platform.names
        form.input :highlighted
        form.input :disabled_kinds, as: :check_boxes, label: WarpEngine::Admin.t("softwares.disabled_kinds"),
                collection: WarpEngine::Platform.find(resource.platform, app: resource.app)&.disableable_kinds || [],
                hint: WarpEngine::Admin.t("softwares.disabled_kinds_hint")
        form.input :license
        form.input :product, hint: WarpEngine::Admin.t("softwares.product_hint")
        form.input :desc,  as: :text, input_html: { rows: 4 }
        form.input :story, as: :text, input_html: { rows: 8 }
      end

      if WarpEngine::Catalog::Tags.all.any?
        form.inputs WarpEngine::Admin.t("softwares.tags"), for: [ :tags, WarpEngine::Catalog::Tags.form_object(resource.tags(builtin: true)) ] do |tags|
          WarpEngine::Catalog::Tags.all.each do |tag|
            tags.input tag.key, as: :select, label: tag.label(I18n.locale), include_blank: !tag.required, hint: tag.description(I18n.locale),
                                collection: tag.values.map { |value| [ value.label(I18n.locale), value.key ] }
          end
        end
      end

      if WarpEngine::Feeds::Sync.config.outbound.software_switch?
        opt_in = WarpEngine::Feeds::Sync.config.outbound.software_switch == :opt_in
        form.inputs WarpEngine::Admin.t("common.sync") do
          form.input :sync_enabled, as: :select, label: WarpEngine::Admin.t("softwares.sync_enabled"),
                  collection: [ [ WarpEngine::Admin.t("softwares.sync_default", state: WarpEngine::Admin.t(opt_in ? "common.off" : "common.on").downcase), "" ], [ WarpEngine::Admin.t("common.on"), true ], [ WarpEngine::Admin.t("common.off"), false ] ],
                  include_blank: false,
                  hint: WarpEngine::Admin.t("softwares.sync_hint")
        end
      end

      form.inputs WarpEngine::Admin.t("softwares.source"), for: [ :source, form.object.source || form.object.build_source ] do |source|
        state = { true => WarpEngine::Admin.t("softwares.source_public"), false => WarpEngine::Admin.t("softwares.source_private"), nil => WarpEngine::Admin.t("softwares.source_unchecked") }[source.object.public]
        source.input :url, label: WarpEngine::Admin.t("softwares.repository_url"),
                           hint: (source.object.persisted? ? WarpEngine::Admin.t("softwares.source_check", state: state, error: source.object.verify_error) : WarpEngine::Admin.t("softwares.source_hint"))
        source.input :ref, hint: WarpEngine::Admin.t("softwares.ref_hint")
        source.input :_destroy, as: :boolean, label: WarpEngine::Admin.t("softwares.remove_source") if source.object.persisted?
      end

      form.inputs WarpEngine::Admin.t("softwares.forks") do
        form.input :forks_allowed, label: WarpEngine::Admin.t("softwares.allow_forks"), hint: WarpEngine::Admin.t("softwares.allow_forks_hint")
        form.input :fork_of_engine, label: WarpEngine::Admin.t("softwares.fork_of_engine"), hint: WarpEngine::Admin.t("softwares.fork_of_engine_hint")
        form.input :fork_of_name, label: WarpEngine::Admin.t("softwares.fork_of_name")
        form.input :fork_of_version, label: WarpEngine::Admin.t("softwares.fork_of_version")
        form.input :fork_of_repo, label: WarpEngine::Admin.t("softwares.fork_of_repo")
      end

      form.actions if authorized?(:update, resource)
    end
  end

  (WarpEngine::Admin::SoftwareTabs::FIXED + [ WarpEngine::Admin::SoftwareTabs::FEEDS ]).each do |tab|
    member_action tab.to_sym do
      # @type self: CatalogAdmin::Controller
      @page_title = resource.title
    end
  end

  WarpEngine::Admin::SoftwareTabs.additional_resources.each do |extra|
    member_action extra.association do
      # @type self: CatalogAdmin::Controller
      @page_title = resource.title
      @extra = extra
      render :additional_resource
    end
  end

  member_action :feed_metadata, method: :post do
    WarpEngine::Feeds::SoftwareMetadataService.new.save(feed: metadata_feed, software: resource, data: params.fetch(:data, {}).to_unsafe_h) # steep:ignore UnannotatedEmptyCollection
    redirect_to feeds_admin_software_path(resource, feed: params[:feed]), notice: WarpEngine::Admin.t("softwares.metadata_saved", feed: params[:feed])
  rescue WarpEngine::Feeds::SoftwareMetadataService::NoSchema => e
    redirect_to feeds_admin_software_path(resource, feed: params[:feed]), alert: e.message
  end

  member_action :feed_publish, method: :post do
    outcome = WarpEngine::Feeds::PublishingService.new.publish(feed: publishing_feed, names: [ resource.name ]).first
    feed_outcome(outcome)
  rescue WarpEngine::Feeds::PublishingService::NotPublishing => e
    back_to_tab alert: e.message
  end

  member_action :feed_send_pending, method: :post do
    feed_outcome(WarpEngine::Feeds::PublishingService.new.release_pending(feed: publishing_feed, id: pending_delivery_id))
  rescue WarpEngine::Feeds::PublishingService::NotPublishing, ActiveRecord::RecordNotFound => e
    back_to_tab alert: e.message
  end

  member_action :feed_drop_pending, method: :post do
    WarpEngine::Feeds::PublishingService.new.drop_pending(feed: publishing_feed, id: pending_delivery_id)
    back_to_tab notice: WarpEngine::Admin.t("softwares.pending_dropped", feed: params[:feed])
  rescue WarpEngine::Feeds::PublishingService::NotPublishing, ActiveRecord::RecordNotFound => e
    back_to_tab alert: e.message
  end

  batch_action :destroy, confirm: proc { WarpEngine::Admin.t("common.delete_selected") }, if: proc { authorized?(:destroy, WarpEngine::Catalog::Software) } do |ids|
    scoped_collection.where(id: ids).find_each(&:soft_delete!)
    redirect_to collection_path, notice: WarpEngine::Admin.t("common.deleted")
  end

  controller do
    # @implements CatalogAdmin::Controller

    def scoped_collection
      super.kept.includes(:taggings, { releases: :release_assets }, software_images: :image)
    end

    def find_resource
      scoped_collection.find(params[:id])
    end

    def build_new_resource
      attributes = resource_params.first || {}
      software = WarpEngine::Catalog::SoftwareRepository.revive_by_name(attributes[:name])
      if software.persisted?
        require_right!(:update, :softwares, software: software)
      elsif WarpEngine.config.access_control.enabled?
        software.owner = current_active_admin_user
      end
      software.tap { |record| record.assign_attributes(attributes) }
    end

    def save_resource(object)
      object.owner_type = object.owner_id && WarpEngine.config.admin_api.owner_class_name if object.owner_id_changed? && !object.new_record?
      check_asset_paths!(object)
      super
    end

    def update
      super do |success, failure|
        success.html { redirect_to tab_path(params[:tab]) }
        failure.html { render tab_template(params[:tab]) }
      end
    end

    def destroy
      resource.soft_delete!
      redirect_to collection_path, notice: WarpEngine::Admin.t("common.deleted")
    end

    private

    def check_asset_paths!(software)
      return if allowed_to?(:update, :release_assets)

      software.releases.each do |release|
        release.release_assets.select { |asset| asset.changed? && !asset.discarded? }.each do |asset|
          next if WarpEngine::Catalog::ReleaseLayout.inside?(software.name, release.version, asset.path)

          require_right!(:update, :release_assets)
        end
      end
    end

    def pending_delivery_id = WarpEngine::Feeds::FeedDeliveryRepository.pending(params[:feed].to_s, software_id: resource.id).find(params[:delivery]).id

    def tab_path(tab)
      return admin_software_path(resource) unless WarpEngine::Admin::SoftwareTabs.member?(tab)

      url_for(action: tab, id: resource.id, feed: params[:feed].presence, only_path: true)
    end

    def tab_template(tab)
      @extra = WarpEngine::Admin::SoftwareTabs.additional_resource(tab)
      return :additional_resource if @extra
      return tab.to_sym if WarpEngine::Admin::SoftwareTabs.member?(tab)

      :show
    end

    def back_to_tab(**flash) = redirect_back(fallback_location: admin_software_path(resource), **flash)

    def publishing_feed = WarpEngine::Feeds.publishing_feed(params[:feed])

    def metadata_feed = WarpEngine::Feeds.metadata_feed(params[:feed])

    def feed_outcome(outcome)
      if outcome.queued
        back_to_tab notice: WarpEngine::Admin.t("softwares.queued", feed: params[:feed])
      else
        back_to_tab alert: "#{params[:feed]}: #{outcome.reason}"
      end
    end
  end
end
