ActiveAdmin.register WarpEngine::Access::DeviceGrant, as: "Device Sign-in" do
  actions :index, :show

  menu parent: WarpEngine::Admin::Menu.parent(:access), label: proc { WarpEngine::Admin.t("device_grants.menu") },
       if: proc { (WarpEngine.identity_configured? || WarpEngine.config.admin_api.enabled?) && authorized?(:read, WarpEngine::Access::DeviceGrant) }

  config.sort_order = "created_at_desc"
  config.batch_actions = false

  scope :all, default: true
  scope(:pending)  { |scope| scope.where(approved_at: nil, denied_at: nil).where(expires_at: Time.current..) }
  scope(:approved) { |scope| scope.where.not(approved_at: nil) }
  scope(:denied)   { |scope| scope.where.not(denied_at: nil) }

  index do
    id_column
    column(WarpEngine::Admin.t("common.code")) { |grant| code grant.formatted_user_code, style: "font-family:monospace;" }
    column(WarpEngine::Admin.t("common.device")) { |grant| grant.client_name }
    column(WarpEngine::Admin.t("common.state")) { |grant| status_tag grant.state.to_s }
    column(WarpEngine::Admin.t("common.who")) do |grant|
      next "—" if grant.subject_id.blank?

      subject = grant.subject
      subject.try(:email) || subject.try(:name) || "#{grant.subject_type} ##{grant.subject_id}"
    end
    column :expires_at
    column :created_at
  end

  filter :client_name_cont, label: proc { WarpEngine::Admin.t("common.device") }
  filter :created_at
  filter :expires_at

  show do
    attributes_table do
      row(WarpEngine::Admin.t("device_grants.user_code")) { |grant| code grant.formatted_user_code, style: "font-family:monospace;" }
      row(WarpEngine::Admin.t("common.device")) { |grant| grant.client_name }
      row(WarpEngine::Admin.t("common.state")) { |grant| status_tag grant.state.to_s }
      row(WarpEngine::Admin.t("common.who")) do |grant|
        next "—" if grant.subject_id.blank?

        subject = grant.subject
        subject.try(:email) || subject.try(:name) || "#{grant.subject_type} ##{grant.subject_id}"
      end

      row(WarpEngine::Admin.t("common.token")) do |grant|
        token = grant.application_token
        next "—" if token.nil?

        link_to "#{token.token_prefix}… (#{token.name})", admin_application_token_path(token)
      end
      row :approved_at
      row :denied_at
      row :expires_at
      row :created_at
    end
  end
end
