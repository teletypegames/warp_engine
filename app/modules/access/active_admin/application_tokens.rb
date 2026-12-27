ActiveAdmin.register WarpEngine::Access::ApplicationToken, as: "Application Token" do
  actions :index, :show, :new, :create, :edit, :update, :destroy
  permit_params do
    list = %i[name expires_at scopes_string unrestricted]
    params[:action] == "create" ? list + [ :owner_id ] : list
  end

  menu parent: WarpEngine::Admin::Menu.parent(:access), label: "App Tokens"

  config.sort_order = "created_at_desc"
  config.batch_actions = false

  scope :all, default: true
  scope("Active")  { |scope| scope.where("expires_at IS NULL OR expires_at > ?", Time.current) }
  scope("Expired") { |scope| scope.where("expires_at <= ?", Time.current) }

  catalog_sql = %(JSON_CONTAINS(COALESCE(scopes, '[]'), '"catalog"'))
  admin_sql = WarpEngine::Access::ApplicationToken::ADMIN_SCOPES
              .map { |s| %(JSON_CONTAINS(COALESCE(scopes, '[]'), '"#{s}"')) }.join(" OR ")
  sync_sql = %(JSON_CONTAINS(COALESCE(scopes, '[]'), '"sync"'))
  scope("Publishing") { |scope| scope.where("NOT #{catalog_sql} AND NOT (#{admin_sql}) AND NOT #{sync_sql}") }
  scope("Clients")    { |scope| scope.where(catalog_sql) }
  scope("Admin API")  { |scope| scope.where(admin_sql) }
  scope("Sync")       { |scope| scope.where(sync_sql) }

  index do
    id_column
    column :name
    column("Token") { |t| code "#{t.token_prefix}…", style: "font-family:monospace;" }
    column("Owner") { |t| t.owner.try(:email) || t.owner.try(:name) || "#{t.owner_type} ##{t.owner_id}" }
    column("Scopes") { |t| t.scopes_string }
    column :unrestricted
    column :expires_at
    column :last_used_at
    column :created_at
    actions
  end

  filter :name_cont, label: "Name"
  filter :token_prefix_cont, label: "Token prefix"
  filter :expires_at
  filter :last_used_at

  form do |f|
    owner_class = WarpEngine.config.application_token_owner_class&.safe_constantize
    f.inputs do
      if f.object.new_record?
        if owner_class
          f.input :owner_id, as: :select, label: owner_class.name,
                  collection: (allowed_to?(:update, :application_tokens) ? owner_class.all : [ current_active_admin_user ]).map { |owner| [ owner.try(:email) || owner.try(:name) || "##{owner.id}", owner.id ] },
                  include_blank: false
        else
          f.template.concat(f.template.content_tag(:li,
            "application_token_owner_class is not configured — tokens cannot be created.",
            class: "flash flash_error"))
        end
      end
      f.input :name
      f.input :scopes_string, label: "Scopes (comma separated)",
              hint: %(The "update" scope is required for /build/publish, the "upload" scope for /build/upload, the "catalog" scope for a client reading the API. Client tokens are normally issued by device sign-in rather than created here. "admin:read", "admin:write" and "admin:tokens" open the Admin API at /api/admin/v2; only an admin owner may hold them. "sync" tokens are issued on a Sync Peer's page (Issue inbound token), owned by that peer.)
      f.input :unrestricted, hint: "Internal token: exempt from owner isolation (enforce_software_ownership)."
      f.input :expires_at, hint: "Leave empty for a token that never expires."
    end
    f.actions
  end

  action_item :rotate, only: :show do
    if WarpEngine.ci.configured? && authorized?(:rotate, resource)
      link_to "Rotate Token", rotate_admin_application_token_path(resource),
              method: :post, data: { confirm: "This will revoke the current token, create a new one, and push it to Woodpecker. Continue?" }
    end
  end

  member_action :rotate, method: :post do
    result = WarpEngine::Access::ApplicationTokenService.new.rotate(resource)
    if result[:rotated]
      session[:warp_engine_plain_token] = result[:new_token].plain_token
      redirect_to resource_path(result[:new_token]),
        notice: "Token rotated and synced to #{result.dig(:sync_result, :synced)&.size || 0} CI repositories"
    else
      redirect_to resource_path(resource),
        alert: "Rotation failed: #{result[:reason]}"
    end
  end

  show do
    if (plain = controller.instance_variable_get(:@plain_token))
      panel "Token: shown only once, copy it now", class: "we-panel-warn" do
        pre plain, class: "we-secret"
      end
    end
    attributes_table do
      row :id
      row :name
      row("Token") { |t| code "#{t.token_prefix}… (SHA256 digest stored)" }
      row("Owner") { |t| "#{t.owner_type} ##{t.owner_id} — #{t.owner.try(:email) || t.owner.try(:name)}" }
      row("Scopes") { |t| t.scopes_string }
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
            flash[:notice] = "Token created and synced to #{result[:synced].size} CI repositories." # steep:ignore NoMethod
            if result[:failed].any?
              flash[:alert] = "Failed to sync to #{result[:failed].size} CI repositories." # steep:ignore NoMethod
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

      object.errors.add(:scopes_string, "your role does not allow a token with #{refused.join(', ')}")
      false
    end

    def show # steep:ignore UndeclaredMethodDefinition
      @plain_token = session.delete(:warp_engine_plain_token) # steep:ignore NoMethod, UnknownInstanceVariable
      show! # steep:ignore NoMethod
    end

    def destroy # steep:ignore UndeclaredMethodDefinition
      WarpEngine::Access::ApplicationTokenService.new.revoke(resource) # steep:ignore NoMethod
      redirect_to collection_path, notice: "Token revoked and Woodpecker secrets cleaned up." # steep:ignore NoMethod
    end
  end
end
