module AccessControlHelpers
  def self.included(base)
    base.after { WarpEngine.config.access_control = nil }
  end

  def use_access_control(&extra)
    WarpEngine::Configuration::DSL.apply(WarpEngine.config) do
      access_control do
        role(:admin) { can :manage, :all }
        role(:editor) do
          can :read, :all
          can :manage, group(:catalog) + %i[feeds]
          can %i[trigger sync], :ci_repositories
          can :pair, :sync_peers
          cannot :manage, group(:access)
          can :create, :application_tokens
        end
        role(:author) do
          can :read, :all
          cannot :manage, group(:access)
          can :create, :softwares
          can %i[update destroy], :softwares, own: true
          can :manage, %i[releases release_assets links sources software_images extras store_updates], own: true
          can %i[publish update retry], :feeds, own: true
          can %i[update trigger], :ci_repositories, own: true
        end
        role(:viewer) do
          can :read, :all
          cannot :read, group(:access)
        end
        default_role :viewer
        instance_eval(&extra) if extra
      end
    end
  end

  def token_for(role, *scopes)
    person = create(:test_owner, name: role.to_s)
    WarpEngine::Access::RoleService.new.grant(subject: person, role: role)
    create(:application_token, owner: person, scopes: scopes.presence || %w[admin:read admin:write admin:tokens])
  end
end
