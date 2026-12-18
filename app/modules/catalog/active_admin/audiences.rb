ActiveAdmin.register_page "Audiences" do
  menu parent: WarpEngine::Admin::Menu.parent(:catalog), label: "Audiences"

  content do
    para "Which softwares each audience gets, as tag:value entries: allow (within one tag any of them, across tags all) and deny " \
         "(one match keeps a software out). public gates the public feeds, clients the default list of the store engines. " \
         "A saved rule overrides the host's code until it is reset.", class: "we-muted"

    WarpEngine::Catalog::AudienceService.new.list.each do |entry|
      panel "#{entry.key} — #{entry.source == :admin ? 'set here' : "from the host's code"}" do
        form action: admin_audiences_update_path, method: :post do
          input type: :hidden, name: :authenticity_token, value: form_authenticity_token
          input type: :hidden, name: :key, value: entry.key
          para do
            label "Allow", for: "allow_#{entry.key}"
            input type: :text, id: "allow_#{entry.key}", name: :allow, value: entry.rule.allow.join(", "), size: 80
          end
          para do
            label "Deny", for: "deny_#{entry.key}"
            input type: :text, id: "deny_#{entry.key}", name: :deny, value: entry.rule.deny.join(", "), size: 80
          end
          input type: :submit, value: "Save"
        end
        if entry.source == :admin
          para "In code: allow #{entry.code_rule.allow.join(', ').presence || '—'}; deny #{entry.code_rule.deny.join(', ').presence || '—'}",
               class: "we-muted"
          form action: admin_audiences_reset_path, method: :post do
            input type: :hidden, name: :authenticity_token, value: form_authenticity_token
            input type: :hidden, name: :key, value: entry.key
            input type: :submit, value: "Reset to the code"
          end
        end
      end
    end
  end

  page_action :update, method: :post do
    WarpEngine::Catalog::AudienceService.new.update(key: params[:key], allow: params[:allow].to_s, deny: params[:deny].to_s)
    redirect_to admin_audiences_path, notice: "The #{params[:key]} rule is saved."
  rescue ArgumentError, ActiveRecord::RecordInvalid => e
    redirect_to admin_audiences_path, alert: e.message
  end

  page_action :reset, method: :post do
    WarpEngine::Catalog::AudienceService.new.reset(key: params[:key])
    redirect_to admin_audiences_path, notice: "The #{params[:key]} rule follows the host's code again."
  rescue ArgumentError => e
    redirect_to admin_audiences_path, alert: e.message
  end
end
