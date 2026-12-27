ActiveAdmin.register WarpEngine::Access::RoleAssignment, as: "Role" do
  actions :index, :new, :create, :destroy
  permit_params :subject_id, :role

  menu parent: WarpEngine::Admin::Menu.parent(:access), label: "Roles",
       if: proc { WarpEngine.config.access_control.assignments? && authorized?(:read, WarpEngine::Access::RoleAssignment) }

  config.sort_order = "role_asc"
  config.batch_actions = false
  config.filters = false

  index do
    column("Person") { |assignment| assignment.subject.try(:email) || assignment.subject.try(:name) || "#{assignment.subject_type} ##{assignment.subject_id}" }
    column("Role") { |assignment| WarpEngine.config.access_control.roles[assignment.role.to_sym]&.label || "#{assignment.role} (no longer declared)" }
    column("Given by") { |assignment| assignment.granted_by.try(:email) || assignment.granted_by.try(:name) }
    column :created_at
    actions
    default_role = WarpEngine.config.access_control.roles[WarpEngine.config.access_control.default_role]
    para "Whoever has no role here is #{default_role.label}.", class: "we-muted" if default_role
  end

  form do |f|
    owner_class = WarpEngine.config.admin_api.owner_class_name&.safe_constantize
    people = owner_class ? owner_class.all.to_a : [] #: Array[untyped]
    f.inputs do
      f.input :subject_id, as: :select, label: "Person", include_blank: false,
                           collection: people.map { |person| [ person.try(:email) || person.try(:name) || "##{person.id}", person.id ] }
      f.input :role, as: :select, include_blank: false,
                     collection: WarpEngine.config.access_control.roles.values.map { |role| [ role.label, role.key ] }
    end
    f.actions
  end

  controller do
    def create # steep:ignore UndeclaredMethodDefinition
      attributes = resource_params.first # steep:ignore NoMethod
      person = WarpEngine.config.admin_api.owner_class_name.to_s.constantize.find(attributes[:subject_id])
      WarpEngine::Access::RoleService.new.grant(subject: person, role: attributes[:role].to_s, by: current_active_admin_user) # steep:ignore NoMethod
      redirect_to collection_path, notice: "The role is given." # steep:ignore NoMethod
    rescue WarpEngine::Access::RoleService::UnknownRole => e
      redirect_to collection_path, alert: e.message # steep:ignore NoMethod
    end

    def destroy # steep:ignore UndeclaredMethodDefinition
      WarpEngine::Access::RoleService.new.remove(resource) # steep:ignore NoMethod
      redirect_to collection_path, notice: "The role is taken back." # steep:ignore NoMethod
    rescue WarpEngine::Access::RoleService::LastFullRole => e
      redirect_to collection_path, alert: e.message # steep:ignore NoMethod
    end
  end
end
