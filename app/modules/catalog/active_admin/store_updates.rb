ActiveAdmin.register_page "Store Updates" do
  menu parent: WarpEngine::Admin::Menu.parent(:catalog), label: "Store Updates",
       if: proc { WarpEngine::Catalog::Storefronts.all.any?(&:track_updates) || WarpEngine::Catalog::SoftwareLinkRepository.tracked.exists? }

  content title: "Store Updates" do
    service = WarpEngine::Catalog::StoreUpdateService.new
    storefront = params[:storefront].presence
    all = params[:all] == "1"
    rows = service.rows(storefront: storefront, all: all)

    para "The store links a new release is carried to by hand (track updates on the link). A row is due while the release last " \
         "carried there is not the latest stable one; a tick names the release seen here, so one that came out meanwhile stays due.",
         class: "we-muted"

    div class: "we-tabs" do
      tracked = WarpEngine::Catalog::Storefronts.all.select { |front| front.track_updates || front.key == storefront }
      ([ nil ] + tracked).each do |front|
        key = front&.key
        a front ? front.label : "Every store", href: admin_store_updates_path(storefront: key, all: (all ? "1" : nil)),
                                               class: "we-tab#{' we-tab-active' if key == storefront}"
      end
      a(all ? "Only the due ones" : "All", href: admin_store_updates_path(storefront: storefront, all: (all ? nil : "1")), class: "we-tab")
    end

    if rows.empty?
      para(all ? "No store link follows its updates." : "Nothing to carry: every tracked store has the latest release.", class: "we-muted")
    else
      form action: admin_store_updates_carry_path, method: "post" do
        input type: "hidden", name: "authenticity_token", value: form_authenticity_token
        input type: "hidden", name: "storefront", value: storefront.to_s
        input type: "hidden", name: "all", value: (all ? "1" : "")
        table class: "index_table we-su-table" do
          thead do
            tr do
              [ "", "Software", "Store", "In the store", "Latest", "Files and notes", "Carried" ].each { |heading| th heading }
            end
          end
          tbody do
            rows.each do |row|
              link = row.link
              latest = row.latest or next
              tr class: (row.due? ? "we-su-due" : "we-su-done") do
                td { input(type: "checkbox", name: "carry[]", value: "#{link.id}:#{latest.id}") if row.due? }
                td { a link.software.title.presence || link.software.name, href: admin_software_path(link.software) }
                td { a link.storefront_record&.label || link.storefront, href: link.url, target: "_blank", rel: "noopener" }
                td row.carried&.version || "unknown"
                td { a latest.version, href: admin_release_path(latest) }
                td do
                  div latest.release_assets.map(&:kind).sort.join(", ").presence || "no files", class: "we-su-files"
                  div latest.notes.to_s.truncate(160), class: "we-muted" if latest.notes.present?
                end
                td do
                  if row.updated
                    span "#{row.link.carried_at&.strftime('%m-%d')} "
                    button "Undo", type: "submit", name: "uncarry", value: link.id, class: "we-su-undo", formaction: admin_store_updates_uncarry_path
                  else
                    span "due"
                  end
                end
              end
            end
          end
        end
        input type: "submit", value: "Mark the ticked ones carried", class: "button" if rows.any?(&:due?)
      end
    end
  end

  page_action :carry, method: :post do
    service = WarpEngine::Catalog::StoreUpdateService.new
    stale = [] #: Array[String]
    pairs = Array(params[:carry]) #: Array[untyped]
    pairs.each do |pair|
      link_id, release_id = pair.to_s.split(":", 2)
      service.carry!(link_id: link_id.to_s, release_id: release_id.to_s)
    rescue WarpEngine::Catalog::StoreUpdateService::NotLatest
      stale << link_id.to_s
    end
    back = admin_store_updates_path(storefront: params[:storefront].presence, all: params[:all].presence)
    if stale.any?
      redirect_to back, alert: "A newer release came out for #{stale.size} of them meanwhile; they stay due."
    else
      redirect_to back, notice: "Marked carried."
    end
  end

  page_action :uncarry, method: :post do
    WarpEngine::Catalog::StoreUpdateService.new.uncarry!(link_id: params[:uncarry])
    redirect_to admin_store_updates_path(storefront: params[:storefront].presence, all: params[:all].presence), notice: "The tick is taken back."
  end
end
