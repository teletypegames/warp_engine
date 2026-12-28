ActiveAdmin.register WarpEngine::Clients::Config, as: "Store Engine" do
  permit_params :client, :software_name, :name, :store_key, :subfolder, :logo_urls, :pinned_version

  menu parent: WarpEngine::Admin::Menu.parent(:platform), label: proc { WarpEngine::Admin.t("store_engines.menu") }

  config.sort_order = "client_asc"
  config.filters = false

  index do
    column :client
    column(:software) { |record| record.software_name.presence || WarpEngine::Clients.find(record.client)&.software }
    column :name
    column :store_key
    column :pinned_version
    column(:installer) { |record| "/api/stores/#{record.client}/install.sh" }
    actions
  end

  show do
    attributes_table do
      row :client
      row :software_name
      row :name
      row :store_key
      row :subfolder
      row(:listing) do |record|
        rule = WarpEngine.config.client_rules[record.client]
        rule ? WarpEngine::Admin.t("store_engines.rule", allow: rule.allow.join(", ").presence || "-", deny: rule.deny.join(", ").presence || "-") : WarpEngine::Admin.t("store_engines.clients_audience")
      end
      row(:logo_urls) { |record| safe_join(Array(record.logo_urls), tag.br) }
      row :pinned_version
      row(:installer) { |record| "curl -fsSL #{request.base_url}/api/stores/#{record.client}/install.sh | sh" }
      row :updated_at
    end
  end

  form do |form|
    form.inputs WarpEngine::Admin.t("store_engines.engine") do
      form.input :client, as: :select, collection: WarpEngine::Clients.keys, include_blank: false
      form.input :software_name, hint: WarpEngine::Admin.t("store_engines.software_name_hint")
      form.input :name, hint: WarpEngine::Admin.t("store_engines.name_hint")
      form.input :store_key, label: WarpEngine::Admin.t("store_engines.store_key"), hint: WarpEngine::Admin.t("store_engines.store_key_hint")
      form.input :subfolder, hint: WarpEngine::Admin.t("store_engines.subfolder_hint")
      form.input :logo_urls, as: :text, input_html: { rows: 3, value: Array(form.object.logo_urls).join("\n") },
                          hint: WarpEngine::Admin.t("store_engines.logo_urls_hint")
      form.input :pinned_version, hint: WarpEngine::Admin.t("store_engines.pinned_hint")
    end
    form.actions
  end
end
