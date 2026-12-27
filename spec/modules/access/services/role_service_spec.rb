require "rails_helper"

RSpec.describe WarpEngine::Access::RoleService do
  subject(:service) { described_class.new(control: control) }

  let(:control) do
    WarpEngine::Configuration::AccessControlDSL.build do
      role(:admin) { can :manage, :all }
      role(:almost) do
        can :manage, :all
        cannot :destroy, :files
      end
    end
  end
  let(:person) { create(:test_owner) }
  let(:other) { create(:test_owner) }

  before { allow(WarpEngine.config).to receive(:access_control).and_return(control) }

  def roles(subject) = WarpEngine::Access::RoleAssignmentRepository.roles_of(subject)

  it "gives a role once and remembers who gave it" do
    first = service.grant(subject: person, role: :admin, by: other)

    expect(service.grant(subject: person, role: "admin")).to eq(first)
    expect(first.granted_by).to eq(other)
    expect(roles(person)).to eq(%w[admin])
  end

  it "refuses an unknown role" do
    expect { service.grant(subject: person, role: :king) }.to raise_error(described_class::UnknownRole)
  end

  it "takes a role back, and says when there was none" do
    service.grant(subject: person, role: :almost)

    expect(service.revoke(subject: person, role: :almost)).to be(true)
    expect(service.revoke(subject: person, role: :almost)).to be(false)
  end

  it "keeps the last one who may do everything" do
    service.grant(subject: person, role: :admin)
    service.grant(subject: other, role: :almost)

    expect { service.revoke(subject: person, role: :admin) }.to raise_error(described_class::LastFullRole)
    expect(roles(person)).to eq(%w[admin])
  end

  it "does not count a holder who is gone" do
    service.grant(subject: person, role: :admin)
    service.grant(subject: other, role: :admin)
    other.delete

    expect { service.revoke(subject: person, role: :admin) }.to raise_error(described_class::LastFullRole)
  end

  it "takes it back while another one has it" do
    service.grant(subject: person, role: :admin)
    service.grant(subject: other, role: :admin)

    expect(service.revoke(subject: person, role: :admin)).to be(true)
  end
end
