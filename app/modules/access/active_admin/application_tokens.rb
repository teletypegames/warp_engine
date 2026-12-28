ActiveAdmin.register WarpEngine::Access::ApplicationToken, as: "Application Token" do
  actions :index, :show, :new, :create, :edit, :update, :destroy
  permit_params do
    list = %i[name expires_at scopes_string unrestricted]
    params[:action] == "create" ? list + [ :owner_id ] : list
  end

  menu parent: WarpEngine::Admin::Menu.parent(:access), label: proc { WarpEngine::Admin.t("application_tokens.menu") }

  config.sort_order = "created_at_desc"
  config.batch_actions = false

  scope :all, default: true
  scope(:active)  { |scope| scope.where("expires_at IS NULL OR expires_at > ?", Time.current) }
  scope(:expired) { |scope| scope.where("expires_at <= ?", Time.current) }

  catalog_sql = %(JSON_CONTAINS(COALESCE(scopes, '[]'), '"catalog"'))
  admin_sql = WarpEngine::Access::ApplicationToken::ADMIN_SCOPES
              .map { |scope_name| %(JSON_CONTAINS(COALESCE(scopes, '[]'), '"#{scope_name}"')) }.join(" OR ")
  sync_sql = %(JSON_CONTAINS(COALESCE(scopes, '[]'), '"sync"'))
  scope(:publishing) { |scope| scope.where("NOT #{catalog_sql} AND NOT (#{admin_sql}) AND NOT #{sync_sql}") }
  scope(:clients)    { |scope| scope.where(catalog_sql) }
  scope(:admin_api)  { |scope| scope.where(admin_sql) }
  scope(:sync)       { |scope| scope.where(sync_sql) }

  index do
    id_column
    column :name
    column(WarpEngine::Admin.t("common.token")) { |token| code "#{token.token_prefix}…", style: "font-family:monospace;" }
    column(WarpEngine::Admin.t("common.owner")) { |token| token.owner.try(:email) || token.owner.try(:name) || "#{token.owner_type} ##{token.owner_id}" }
    column(WarpEngine::Admin.t("common.scopes")) { |token| token.scopes_string }
    column :unrestricted
    column :expires_at
    column :last_used_at
    column :created_at
    actions
  end

  filter :name_cont, label: proc { WarpEngine::Admin.t("common.name") }
  filter :token_prefix_cont, label: proc { WarpEngine::Admin.t("application_tokens.token_prefix") }
  filter :expires_at
  filter :last_used_at

  form do |form|
    owner_class = WarpEngine.config.application_token_owner_class&.safe_constantize
    form.inputs do
      if form.object.new_record?
        if owner_class
          form.input :owner_id, as: :select, label: owner_class.name,
                  collection: (allowed_to?(:update, :application_tokens) ? owner_class.all : [ current_active_admin_user ]).map { |owner| [ owner.try(:email) || owner.try(:name) || "##{owner.id}", owner.id ] },
                  include_blank: false
        else
          form.template.concat(form.template.content_tag(:li,
            WarpEngine::Admin.t("application_tokens.no_owner_class"),
            class: "flash flash_error"))
        end
      end
      form.input :name
      form.input :scopes_string, label: WarpEngine::Admin.t("application_tokens.scopes_label"),
              hint: WarpEngine::Admin.t("application_tokens.scopes_hint")
      form.input :unrestricted, hint: WarpEngine::Admin.t("application_tokens.unrestricted_hint")
      form.input :expires_at, hint: WarpEngine::Admin.t("application_tokens.expires_hint")
    end
    form.actions
  end

  action_item :rotate, only: :show do
    if WarpEngine.ci.configured? && authorized?(:rotate, resource)
      link_to WarpEngine::Admin.t("application_tokens.rotate"), rotate_admin_application_token_path(resource),
              method: :post, data: { confirm: WarpEngine::Admin.t("application_tokens.rotate_confirm") }
    end
  end

  member_action :rotate, method: :post do
    result = WarpEngine::Access::ApplicationTokenService.new.rotate(resource)
    if result[:rotated]
      session[:warp_engine_plain_token] = result[:new_token].plain_token
      redirect_to resource_path(result[:new_token]),
        notice: WarpEngine::Admin.t("application_tokens.rotated", count: result.dig(:sync_result, :synced)&.size || 0)
    else
      redirect_to resource_path(resource),
        alert: WarpEngine::Admin.t("application_tokens.rotation_failed", reason: result[:reason])
    end
  end

  show do
    if (plain = controller.instance_variable_get(:@plain_token))
      panel WarpEngine::Admin.t("application_tokens.shown_once"), class: "we-panel-warn" do
        pre plain, class: "we-secret"
      end
    end
    attributes_table do
      row :id
      row :name
      row(WarpEngine::Admin.t("common.token")) { |token| code WarpEngine::Admin.t("application_tokens.digest", prefix: token.token_prefix) }
      row(WarpEngine::Admin.t("common.owner")) { |token| "#{token.owner_type} ##{token.owner_id} — #{token.owner.try(:email) || token.owner.try(:name)}" }
      row(WarpEngine::Admin.t("common.scopes")) { |token| token.scopes_string }
      row :unrestricted
      row :expires_at
      row :last_used_at
      row :created_at
      row :updated_at
    end
  end

  controller do
    def scoped_collection # steep:ignore UndeclaredMethodDefinition
      super.kept # steep:ignore FallbackAny
    end

    def create # steep:ignore UndeclaredMethodDefinition
      create! do |success, _failure| # steep:ignore NoMethod
        success.html do
          session[:warp_engine_plain_token] = resource.plain_token # steep:ignore NoMethod

          result = WarpEngine::Access::ApplicationTokenService.new.provision(resource) # steep:ignore NoMethod
          if result
            flash[:notice] = WarpEngine::Admin.t("application_tokens.created_synced", count: result[:synced].size) # steep:ignore NoMethod
            if result[:failed].any?
              flash[:alert] = WarpEngine::Admin.t("application_tokens.sync_failed", count: result[:failed].size) # steep:ignore NoMethod
            end
          end

          redirect_to resource_path(resource) and return # steep:ignore NoMethod
        end
      end
    end

    def save_resource(object) # steep:ignore UndeclaredMethodDefinition
      object.owner_type = WarpEngine.config.application_token_owner_class if object.owner_type.blank?
      require_right!(:update, :application_tokens) unless object.owner == current_active_admin_user # steep:ignore NoMethod
      refused = access_rights.refused_scopes(Array(object.scopes)) # steep:ignore NoMethod
      return super if refused.empty? # steep:ignore FallbackAny

      object.errors.add(:scopes_string, WarpEngine::Admin.t("application_tokens.scope_refused", scopes: refused.join(", ")))
      false
    end

    def show # steep:ignore UndeclaredMethodDefinition
      @plain_token = session.delete(:warp_engine_plain_token) # steep:ignore NoMethod, UnknownInstanceVariable
      show! # steep:ignore NoMethod
    end

    def destroy # steep:ignore UndeclaredMethodDefinition
      WarpEngine::Access::ApplicationTokenService.new.revoke(resource) # steep:ignore NoMethod
      redirect_to collection_path, notice: WarpEngine::Admin.t("application_tokens.revoked") # steep:ignore NoMethod
    end
  end
end
