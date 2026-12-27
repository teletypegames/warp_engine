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

  menu parent: WarpEngine::Admin::Menu::ROOT, priority: 1, label: "Softwares"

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
          content_tag(:span, "#{tag.label}: #{value.badge_label}", class: "we-tag-chip", title: "#{tag.key}=#{value.key}") if value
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
    filter WarpEngine::Catalog::Tags.scope_name(tag.key).to_sym, as: :select, label: tag.label,
           collection: -> { tag.values.map { |value| [ value.label, value.key ] } + [ [ "(none)", WarpEngine::Catalog::Tags::NONE ] ] }
  end
  filter :highlighted

  sidebar "Publish to", only: tab_pages, priority: 0, if: -> { WarpEngine::Feeds.publishing.any? } do
    WarpEngine::Feeds.publishing.each do |feed|
      render "warp_engine/admin/software_publish", feed: feed, software: resource,
                                                   row: WarpEngine::Feeds::PublishingService.new.software_status(feed: feed, software: resource)
    end
  end

  sidebar "Quick Links", only: tab_pages, priority: 1 do
    site_url = WarpEngine.config.site_url.to_s
    if site_url.present?
      catalog_url = "#{site_url.chomp('/')}/catalog/#{resource.name}"

      div class: "we-quick-link" do
        a href: catalog_url, target: "_blank" do
          text_node WarpEngine::Admin::Icons.svg(:globe)
          text_node "View on site"
        end
      end
    end

    if resource.ci_repository
      div class: "we-quick-link" do
        a href: admin_ci_repository_path(resource.ci_repository) do
          text_node WarpEngine::Admin::Icons.svg(:branch)
          text_node "CI repository"
        end
      end
    end
  end

  sidebar "Sync", only: :show, if: -> { WarpEngine::Feeds::Sync::PeerRepository.any_kept? } do
    lines = WarpEngine::Feeds::Sync::SyncService.new.status(resource)
    if lines.any?
      table_for lines do
        column("Peer") { |line| link_to line.peer.label, admin_sync_peer_path(line.peer) }
        column("Dir") { |line| line.direction == "outbound" ? "out" : "in" }
        column("Last") do |line|
          if line.event
            span(status_tag(line.event.status, class: line.event.succeeded? ? "yes" : (line.event.failed? ? "no" : nil)))
            span "#{line.event.version} · #{line.event.created_at&.strftime('%m-%d %H:%M')}", class: "we-muted"
          else
            span "never", class: "we-muted"
          end
        end
      end
      held = lines.find { |line| line.direction == "outbound" && line.reason }
      para "Not pushed: #{held.reason}", class: "we-muted" if held
      if WarpEngine::Feeds::Sync.outbound? && lines.any? { |line| line.direction == "outbound" }
        para link_to("Push now", admin_sync_runner_path(softwares: resource.name, mode: "latest", filtered: "1", skip_existing: "1",
                                                        channels: WarpEngine::Feeds::Sync.config.outbound.allowed_channels,
                                                        peer_ids: lines.select { |line| line.direction == "outbound" }.map { |line| line.peer.id }))
      end
    else
      para "No peer takes part in sync", class: "we-muted"
    end
    para link_to("All sync events of #{resource.name}", admin_sync_events_path(q: { software_id_eq: resource.id })) if WarpEngine::Feeds::Sync.config.events?
  end

  sidebar "Forks", only: :show, if: -> { resource.fork? || WarpEngine::Current.fork_count(resource).positive? || resource.forks.exists? } do
    para "Fork of #{resource.fork_of_name} (#{resource.fork_of_engine})" if resource.fork?
    forks = WarpEngine::Feeds::Forks::ForkService.new.forks(resource)
    para "#{forks.size} listed fork(s)"
    pending = resource.forks.where(status: "pending").count
    para link_to("#{pending} waiting for moderation", admin_software_forks_path(q: { software_id_eq: resource.id, status_eq: "pending" })) if pending.positive?
    para link_to("All announced forks", admin_software_forks_path(q: { software_id_eq: resource.id })) if resource.forks.exists?
  end

  sidebar "Download Statistics", only: :releases do
    sw = resource
    stats = WarpEngine::Catalog::DownloadStatsService.new.for_software(sw)

    div style: "margin-bottom:12px;" do
      strong "Total downloads: "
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
            column("File") { |row| span row[:file_path].split("/").last, style: "font-family:monospace;font-size:11px;" }
            column("DL") { |row| row[:downloads] }
            column("Last") { |row| row[:last_download_at]&.strftime("%m-%d") }
          end
        else
          para "No downloads", class: "we-muted"
        end
      end
    end
  end

  show title: proc { |sw| sw.title } do
    render "warp_engine/admin/software_tabs", software: resource, current: "show"

    active_admin_form_for [ :admin, resource ], url: admin_software_path(resource, tab: "show"), html: { method: :put, multipart: true } do |f|
      f.inputs "Details" do
        f.input :name
        f.input :title
        f.input :author
        owner_class = WarpEngine.config.admin_api.owner_class_name&.safe_constantize
        if owner_class && allowed_to?(:assign_owner, :softwares, software: resource)
          f.input :owner_id, as: :select, label: "Owner", include_blank: "nobody",
                             collection: owner_class.all.map { |person| [ person.try(:email) || person.try(:name) || "##{person.id}", person.id ] },
                             hint: "Who may change it with a role that covers only the own software"
        end
        f.input :platform, as: :select, collection: WarpEngine::Platform.names
        f.input :highlighted
        f.input :disabled_kinds, as: :check_boxes, label: "Disabled kinds",
                collection: WarpEngine::Platform.find(resource.platform, app: resource.app)&.disableable_kinds || [],
                hint: "Not built, not uploaded, left out of the catalog; web: no web play. The CI marker's disable: key sets them on publish."
        f.input :license
        f.input :product, hint: "The name of the main variant of the same program on another platform (impostor for impostor-c64); empty for the main variant or a program of its own."
        f.input :desc,  as: :text, input_html: { rows: 4 }
        f.input :story, as: :text, input_html: { rows: 8 }
      end

      if WarpEngine::Catalog::Tags.all.any?
        f.inputs "Tags", for: [ :tags, WarpEngine::Catalog::Tags.form_object(resource.tags(builtin: true)) ] do |tags|
          WarpEngine::Catalog::Tags.all.each do |tag|
            tags.input tag.key, as: :select, label: tag.label, include_blank: !tag.required, hint: tag.description,
                                collection: tag.values.map { |value| [ value.label, value.key ] }
          end
        end
      end

      if WarpEngine::Feeds::Sync.config.outbound.software_switch?
        opt_in = WarpEngine::Feeds::Sync.config.outbound.software_switch == :opt_in
        f.inputs "Sync" do
          f.input :sync_enabled, as: :select, label: "Sync to other engines",
                  collection: [ [ "Default (#{opt_in ? 'off' : 'on'})", "" ], [ "On", true ], [ "Off", false ] ],
                  include_blank: false,
                  hint: "Whether the releases of this software go to the sync peers. The denied_* lists of the outbound settings still win."
        end
      end

      f.inputs "Source", for: [ :source, f.object.source || f.object.build_source ] do |source|
        state = { true => "public", false => "private or unreachable", nil => "not checked yet" }[source.object.public]
        source.input :url, label: "Repository URL",
                           hint: (source.object.persisted? ? "Source check: #{state} #{source.object.verify_error}".strip : "The git repository the software is built from")
        source.input :ref, hint: "Branch or tag; empty for the default branch"
        source.input :_destroy, as: :boolean, label: "Remove the source" if source.object.persisted?
      end

      f.inputs "Forks" do
        f.input :forks_allowed, label: "Allow forks", hint: "The developer tools offer a fork when the source repository is public"
        f.input :fork_of_engine, label: "Fork of: engine", hint: "Base URL of the parent's engine; empty when this is no fork"
        f.input :fork_of_name, label: "Fork of: name"
        f.input :fork_of_version, label: "Fork of: version"
        f.input :fork_of_repo, label: "Fork of: repository"
      end

      f.actions if authorized?(:update, resource)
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
    redirect_to feeds_admin_software_path(resource, feed: params[:feed]), notice: "#{params[:feed]} metadata saved."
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
    back_to_tab notice: "Pending #{params[:feed]} delivery dropped."
  rescue WarpEngine::Feeds::PublishingService::NotPublishing, ActiveRecord::RecordNotFound => e
    back_to_tab alert: e.message
  end

  batch_action :destroy, confirm: "Delete the selected records?", if: proc { authorized?(:destroy, WarpEngine::Catalog::Software) } do |ids|
    scoped_collection.where(id: ids).find_each(&:soft_delete!)
    redirect_to collection_path, notice: "Deleted."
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
      redirect_to collection_path, notice: "Deleted."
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
        back_to_tab notice: "Queued for #{params[:feed]}."
      else
        back_to_tab alert: "#{params[:feed]}: #{outcome.reason}"
      end
    end
  end
end
