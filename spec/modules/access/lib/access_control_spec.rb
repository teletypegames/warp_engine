require "rails_helper"

RSpec.describe WarpEngine::Access::Control do
  def build(&block) = WarpEngine::Configuration::AccessControlDSL.build(&block)

  let(:control) do
    build do
      resource :events, model: "Event", group: :site

      role :admin do
        can :manage, :all
      end

      role :editor do
        can :read, :all
        can :manage, group(:catalog) + group(:site)
        cannot :manage, group(:access)
      end

      role :author do
        can :read, :all
        can :create, :softwares
        can %i[update destroy], :softwares, own: true
        can :manage, :links, own: true
      end

      role :viewer, label: "Looks only" do
        can :read, :all
        cannot :read, group(:access)
      end

      default_role :viewer
    end
  end
  let(:owner) { create(:test_owner) }
  let(:own) { create(:software, owner: owner) }
  let(:foreign) { create(:software, owner: create(:test_owner)) }
  let(:unowned) { create(:software) }

  def rights(*keys, subject: owner)
    WarpEngine::Access::Rights.new(control: control, subject: subject, roles: control.roles.values_at(*keys))
  end

  it "covers every resource of the Admin API but the caller's own ones" do
    names = WarpEngine::Admin::Api::Registry.resources.map(&:name) - %i[meta sync_pairings]

    expect(names - WarpEngine::Access::Permissions.all.keys).to be_empty
  end

  describe "without a block" do
    it "is off and allows everything" do
      rights = WarpEngine::Access::Rights.of(nil, control: described_class.new)

      expect(described_class.new).not_to be_enabled
      expect(rights.allows?(:destroy, :files)).to be(true)
    end
  end

  describe "the rules" do
    it "lets the role that manages all do everything there is, and nothing there is not" do
      expect(rights(:admin).allows?(:rotate, :application_tokens)).to be(true)
      expect(rights(:admin).allows?(:destroy, :events)).to be(true)
      expect(rights(:admin).allows?(:destroy, :nothing)).to be(false)
      expect(rights(:admin).allows?(:fly, :softwares)).to be(false)
    end

    it "takes a group back with cannot" do
      expect(rights(:editor).allows?(:update, :events)).to be(true)
      expect(rights(:editor).allows?(:read, :files)).to be(true)
      expect(rights(:editor).allows?(:update, :files)).to be(false)
      expect(rights(:editor).allows?(:read, :application_tokens)).to be(false)
    end

    it "does not count an answer with a secret as read" do
      expect(rights(:viewer).allows?(:read, :local_providers)).to be(true)
      expect(rights(:viewer).allows?(:read_credentials, :local_providers)).to be(false)
    end

    it "does not lose a right to a further role" do
      expect(rights(:admin, :viewer).allows?(:read, :application_tokens)).to be(true)
    end

    it "refuses everything without a role" do
      expect(rights.allows?(:read, :softwares)).to be(false)
    end
  end

  describe "own: true" do
    it "holds for the person's own software only" do
      expect(rights(:author).allows?(:update, :softwares, software: own)).to be(true)
      expect(rights(:author).allows?(:update, :softwares, software: foreign)).to be(false)
      expect(rights(:author).allows?(:update, :softwares, software: unowned)).to be(false)
      expect(rights(:author).allows?(:create, :links, software: own)).to be(true)
      expect(rights(:author).allows?(:create, :links, software: foreign)).to be(false)
    end

    it "refuses when the software is not known" do
      expect(rights(:author).allows?(:update, :softwares)).to be(false)
    end

    it "does not take an owner of another class with the same id for the person" do
      own.update_columns(owner_type: "Image")

      expect(rights(:author).allows?(:update, :softwares, software: own.reload)).to be(false)
    end

    it "does not match an unowned software for an unsaved person" do
      expect(rights(:author, subject: TestOwner.new).allows?(:update, :softwares, software: unowned)).to be(false)
    end

    it "leaves read and the lines without it alone" do
      expect(rights(:author).allows?(:read, :links, software: foreign)).to be(true)
      expect(rights(:author).allows?(:create, :softwares)).to be(true)
    end

    it "answers allows_some? for what the person may do on their own" do
      expect(rights(:author).allows_some?(:update, :softwares)).to be(true)
      expect(rights(:author).allows_some?(:assign_owner, :softwares)).to be(false)
      expect(rights(:viewer).allows_some?(:update, :softwares)).to be(false)
    end
  end

  describe "a wrong block" do
    {
      "an unknown resource"         => [ proc { can :read, :nothing }, /unknown resource nothing/ ],
      "an unknown action"           => [ proc { can :fly, :softwares }, /softwares has no action fly/ ],
      "an unknown action on all"    => [ proc { can :fly, :all }, /no resource has the action fly/ ],
      "an unknown group"            => [ proc { can :read, group(:nothing) }, /no resource is in the group nothing/ ],
      "own on read"                 => [ proc { can :read, :softwares, own: true }, /does not narrow read/ ],
      "own on all"                  => [ proc { can :manage, :all, own: true }, /needs named resources/ ],
      "own on a resource without a software" => [ proc { can :update, :files, own: true }, /belongs to no software/ ]
    }.each do |what, (rule, message)|
      it "refuses #{what}" do
        expect { build { role(:x, &rule) } }.to raise_error(WarpEngine::ConfigurationError, message)
      end
    end

    it "refuses a block without a role, a role declared twice, a taken resource and an unknown default" do
      expect { build { } }.to raise_error(WarpEngine::ConfigurationError, /no role/)
      expect { build { 2.times { role(:x) { can :read, :all } } } }.to raise_error(WarpEngine::ConfigurationError, /twice/)
      expect { build { resource :softwares, group: :site } }.to raise_error(WarpEngine::ConfigurationError, /already there/)
      expect { build { role(:x) { can :read, :all }; default_role :y } }.to raise_error(WarpEngine::ConfigurationError, /names no role/)
    end
  end

  describe "#roles_of" do
    before { allow(WarpEngine.config).to receive(:access_control).and_return(control) }

    it "gives the default role to a person without one, and none to nobody" do
      expect(control.roles_of(owner).map(&:key)).to eq(%i[viewer])
      expect(control.roles_of(nil)).to be_empty
    end

    it "gives the assigned roles, leaving out one no longer declared" do
      WarpEngine::Access::RoleService.new.grant(subject: owner, role: :author)
      WarpEngine::Access::RoleAssignment.new(subject: owner, role: "gone").save!(validate: false)

      expect(control.roles_of(owner).map(&:key)).to eq(%i[author])
      expect(control.roles_of(create(:test_owner)).map(&:key)).to eq(%i[viewer])
    end

    it "asks the host when it keeps the roles" do
      control.role_source = ->(subject) { subject == owner ? %w[editor] : [] }

      expect(control).not_to be_assignments
      expect(control.roles_of(owner).map(&:key)).to eq(%i[editor])
    end
  end

  it "is read from WarpEngine.configure and starts over when the block runs again" do
    config = WarpEngine::Configuration.new
    2.times do
      WarpEngine::Configuration::DSL.apply(config) do
        access_control { role(:admin) { can :manage, :all } }
      end
    end

    expect(config.access_control.roles.keys).to eq(%i[admin])
  end

  it "prints the matrix with the own-only actions marked" do
    matrix = WarpEngine::Access::MatrixService.new(control: control)
    softwares = control.permissions[:softwares]

    expect(matrix.cell(control.roles[:admin], softwares)).to eq("all")
    expect(matrix.cell(control.roles[:author], softwares)).to eq("read create update* destroy*")
    expect(matrix.cell(control.roles[:viewer], control.permissions[:device_grants])).to eq("-")
    expect(matrix.lines).to include("catalog/softwares", "site/events")
  end
end
