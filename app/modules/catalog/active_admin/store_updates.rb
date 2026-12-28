ActiveAdmin.register_page "Store Updates" do
  menu parent: WarpEngine::Admin::Menu.parent(:catalog), label: proc { WarpEngine::Admin.t("store_updates.title") }

  content title: proc { WarpEngine::Admin.t("store_updates.title") } do
    service = WarpEngine::Catalog::StoreUpdateService.new
    base_url = params[:base_url].presence
    all = params[:all] == "1"
    rows = service.rows(base_url: base_url, all: all)

    para WarpEngine::Admin.t("store_updates.intro"),
         class: "we-muted"

    div class: "we-tabs" do
      a WarpEngine::Admin.t("store_updates.every_store"), href: admin_store_updates_path(all: (all ? "1" : nil)), class: "we-tab#{' we-tab-active' if base_url.nil?}"
      service.store_base_urls.each do |address|
        a address.sub(%r{\Ahttps?://(www\.)?}, ""), href: admin_store_updates_path(base_url: address, all: (all ? "1" : nil)),
                                                    class: "we-tab#{' we-tab-active' if address == base_url}"
      end
      a(all ? WarpEngine::Admin.t("store_updates.only_due") : WarpEngine::Admin.t("store_updates.all"), href: admin_store_updates_path(base_url: base_url, all: (all ? nil : "1")), class: "we-tab")
    end

    if rows.empty?
      para(all ? WarpEngine::Admin.t("store_updates.no_pages") : WarpEngine::Admin.t("store_updates.nothing_due"), class: "we-muted")
    else
      form action: admin_store_updates_carry_path, method: "post" do
        input type: "hidden", name: "authenticity_token", value: form_authenticity_token
        input type: "hidden", name: "base_url", value: base_url.to_s
        input type: "hidden", name: "all", value: (all ? "1" : "")
        table class: "index_table we-su-table" do
          thead do
            tr do
              [ "", WarpEngine::Admin.t("common.software"), WarpEngine::Admin.t("store_updates.store"), WarpEngine::Admin.t("store_updates.in_store"), WarpEngine::Admin.t("store_updates.latest"), WarpEngine::Admin.t("store_updates.files_notes"), WarpEngine::Admin.t("store_updates.carried") ].each { |heading| th heading }
            end
          end
          tbody do
            rows.each do |row|
              link = row.link
              latest = row.latest or next
              tr class: (row.due? ? "we-su-due" : "we-su-done") do
                td { input(type: "checkbox", name: "carry[]", value: "#{link.id}:#{latest.id}") if row.due? }
                td { a link.software.title.presence || link.software.name, href: admin_software_path(link.software) }
                td { a link.label, href: link.url, target: "_blank", rel: "noopener" }
                td row.carried&.version || WarpEngine::Admin.t("common.unknown")
                td { a latest.version, href: admin_release_path(latest) }
                td do
                  div latest.release_assets.map(&:kind).sort.join(", ").presence || WarpEngine::Admin.t("store_updates.no_files"), class: "we-su-files"
                  div latest.notes.to_s.truncate(160), class: "we-muted" if latest.notes.present?
                end
                td do
                  if row.updated
                    span "#{row.link.carried_at&.strftime('%m-%d')} "
                    button WarpEngine::Admin.t("store_updates.undo"), type: "submit", name: "uncarry", value: link.id, class: "we-su-undo", formaction: admin_store_updates_uncarry_path
                  else
                    span WarpEngine::Admin.t("store_updates.due")
                  end
                end
              end
            end
          end
        end
        input type: "submit", value: WarpEngine::Admin.t("store_updates.mark"), class: "button" if rows.any?(&:due?) && authorized?(:update)
      end
    end
  end

  page_action :carry, method: :post do
    service = WarpEngine::Catalog::StoreUpdateService.new
    stale = [] #: Array[String]
    pairs = Array(params[:carry]) #: Array[untyped]
    pairs.each { |pair| require_right!(:update, :store_updates, software: service.find(pair.to_s.split(":", 2).first).link.software) }
    pairs.each do |pair|
      link_id, release_id = pair.to_s.split(":", 2)
      service.carry!(link_id: link_id.to_s, release_id: release_id.to_s)
    rescue WarpEngine::Catalog::StoreUpdateService::NotLatest
      stale << link_id.to_s
    end
    back = admin_store_updates_path(base_url: params[:base_url].presence, all: params[:all].presence)
    if stale.any?
      redirect_to back, alert: WarpEngine::Admin.t("store_updates.newer", count: stale.size)
    else
      redirect_to back, notice: WarpEngine::Admin.t("store_updates.marked")
    end
  end

  page_action :uncarry, method: :post do
    service = WarpEngine::Catalog::StoreUpdateService.new
    require_right!(:update, :store_updates, software: service.find(params[:uncarry]).link.software)
    service.uncarry!(link_id: params[:uncarry])
    redirect_to admin_store_updates_path(base_url: params[:base_url].presence, all: params[:all].presence), notice: WarpEngine::Admin.t("store_updates.taken_back")
  end
end
