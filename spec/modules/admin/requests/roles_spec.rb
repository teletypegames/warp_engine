require "rails_helper"
require_relative "../../../support/admin_api_helpers"
require_relative "../../../support/access_control_helpers"
require_relative "../../../support/sync_helpers"

RSpec.describe "Admin API roles", type: :request do
  include AdminApiHelpers
  include AccessControlHelpers

  before { use_access_control }

  let(:viewer) { token_for(:viewer) }
  let(:author) { token_for(:author) }
  let(:editor) { token_for(:editor) }
  let(:boss) { token_for(:admin) }
  let(:own) { create(:software, name: "mine", owner: author.owner) }
  let(:foreign) { create(:software, name: "theirs", owner: editor.owner) }
  let(:unowned) { create(:software, name: "nobodys") }

  def refused(message = nil)
    expect(response).to have_http_status(:forbidden)
    expect(json["error"]).to include(message) if message
  end

  describe "every operation" do
    let(:operations) { WarpEngine::Admin::Api::Registry.operations.reject { |operation| operation.required_scope == :any } }

    it "needs an action the catalogue has" do
      catalogue = WarpEngine::Access::Permissions.all
      unknown = operations.reject { |operation| catalogue[operation.resource.name]&.action?(operation.permission) }

      expect(unknown.map(&:key)).to be_empty
    end

    it "is open only where the operation answers for the caller alone" do
      open = WarpEngine::Admin::Api::Registry.operations - operations

      expect(open.map { |operation| operation.resource.name }.uniq).to contain_exactly(:meta, :sync_pairings)
    end

    it "says which software it is about when a rule may be own: true" do
      owned = WarpEngine::Access::Permissions::OWNED.keys
      silent = operations.select { |operation| owned.include?(operation.resource.name) && operation.permission != :read }
                         .reject { |operation| operation.resource.software || operation.instance_variable_get(:@software) }

      expect(silent.map(&:key)).to be_empty
    end

    it "never answers a secret to read" do
      secret = operations.select { |operation| operation.permission == :read && operation.name.to_s.match?(/credential|token|rotate|secret/) }

      expect(secret).to be_empty
    end

    it "refuses a viewer every write, whatever the token's scopes" do
      principal = WarpEngine::Admin::Api::Principal.from_token(viewer)
      allowed = operations.reject(&:read?).select { |operation| WarpEngine::Admin::Api::Runner.permitted?(operation, principal) }

      expect(allowed.map(&:key)).to be_empty
    end
  end

  it "changes nothing without access control" do
    WarpEngine.config.access_control = nil
    api_patch "/softwares/#{unowned.id}", { title: "New" }

    expect(response).to have_http_status(:ok)
    api_get "/me"
    expect(json["data"]).to include("roles" => nil, "permissions" => nil)
  end

  it "keeps the token's scope a limit of its own" do
    api_patch "/softwares/#{unowned.id}", { title: "New" }, token: token_for(:admin, "admin:read")

    refused "admin:write"
  end

  it "gives a person without a role the default one" do
    api_get "/softwares"
    expect(response).to have_http_status(:ok)

    api_patch "/softwares/#{unowned.id}", { title: "New" }
    refused "Your role does not allow update on softwares"
  end

  it "follows a role taken back on the next call" do
    api_patch "/softwares/#{unowned.id}", { title: "New" }, token: editor
    expect(response).to have_http_status(:ok)

    WarpEngine::Access::RoleService.new.revoke(subject: editor.owner, role: :editor)
    api_patch "/softwares/#{unowned.id}", { title: "Newer" }, token: editor
    refused
  end

  it "does not know a token whose person is gone" do
    token = boss
    token.owner.delete
    api_get "/softwares", token: token

    expect(response).to have_http_status(:unauthorized)
  end

  it "takes the roles a host's authenticator names" do
    admin_config.authenticator = ->(_) { WarpEngine::Admin::Api::Principal.new(owner: nil, scopes: %w[admin:read admin:write], roles: %w[editor]) }
    api_patch "/softwares/#{unowned.id}", { title: "New" }
    expect(response).to have_http_status(:ok)

    admin_config.authenticator = ->(_) { WarpEngine::Admin::Api::Principal.new(owner: nil, scopes: %w[admin:read]) }
    api_get "/softwares"
    expect(response).to have_http_status(:unauthorized)
  end

  it "tells the caller its roles and what they allow" do
    api_get "/me", token: author

    expect(json["data"]["roles"]).to eq(%w[author])
    expect(json["data"]["permissions"]["softwares"]).to eq("read" => "all", "create" => "all", "update" => "own", "destroy" => "own")
    expect(json["data"]["permissions"]).not_to have_key("application_tokens")
  end

  it "writes the permission into the OpenAPI document" do
    expect(openapi_document.dig("paths", "/links/{id}", "patch", "x-permission")).to eq("links.update")
  end

  describe "an author" do
    it "changes the own software and no other" do
      api_patch "/softwares/#{own.id}", { title: "New" }, token: author
      expect(response).to have_http_status(:ok)

      [ foreign, unowned ].each do |software|
        api_patch "/softwares/#{software.id}", { title: "New" }, token: author
        refused "only for your own software"
        api_delete "/softwares/#{software.id}", token: author
        refused
      end
      expect(foreign.reload.title).not_to eq("New")
    end

    it "reads every software" do
      api_get "/softwares/#{foreign.id}", token: author

      expect(response).to have_http_status(:ok)
    end

    it "owns what it creates" do
      api_post "/softwares", { name: "fresh", title: "Fresh", platform: "tic80" }, token: author

      expect(response).to have_http_status(:created)
      expect(WarpEngine::Catalog::Software.find_by(name: "fresh").owner).to eq(author.owner)
    end

    it "does not bring back somebody else's deleted software by its name" do
      [ foreign, unowned ].each do |software|
        software.soft_delete!
        api_post "/softwares", { name: software.name, title: "Taken", platform: "tic80" }, token: author

        refused
        expect(software.reload).to be_discarded
      end
    end

    it "brings back its own" do
      own.soft_delete!
      api_post "/softwares", { name: "mine", title: "Back", platform: "tic80" }, token: author

      expect(response).to have_http_status(:created)
    end

    it "cannot give a software away or take one" do
      api_patch "/softwares/#{own.id}", { ownerId: editor.owner.id }, token: author
      refused
      api_post "/softwares", { name: "gift", title: "Gift", platform: "tic80", ownerId: editor.owner.id }, token: author
      refused
      expect(own.reload.owner).to eq(author.owner)

      api_patch "/softwares/#{own.id}", { title: "Echo", ownerId: author.owner.id }, token: author
      expect(response).to have_http_status(:ok)
    end

    it "adds links and releases to the own software only" do
      { "links" => { url: "https://example.org" }, "releases" => { version: "1.0" } }.each do |what, body|
        api_post "/softwares/#{own.id}/#{what}", body, token: author
        expect(response).to have_http_status(:created)
        api_post "/softwares/#{foreign.id}/#{what}", body, token: author
        refused
      end
    end

    it "changes a record by its id only when it hangs on the own software" do
      mine = create(:release, software: own)
      other = create(:release, software: foreign)

      api_delete "/releases/#{other.id}", token: author
      refused
      api_delete "/releases/#{mine.id}", token: author
      expect(response).to have_http_status(:no_content)
      api_delete "/releases/0", token: author
      expect(response).to have_http_status(:not_found)
    end

    it "names only files of the own release in an asset" do
      release = create(:release, software: own, version: "1.0")
      root = WarpEngine.config.file_container_path.to_s
      paths = { "#{root}/mine/1.0/mine-1.0.tic" => :created, "#{root}/theirs/1.0/theirs-1.0.tic" => :forbidden,
                "#{root}/mine/1.0/../../theirs/1.0/x.tic" => :forbidden, "/etc/passwd" => :forbidden }

      paths.each do |path, status|
        release.release_assets.destroy_all
        api_post "/releases/#{release.id}/assets", { kind: "cartridge", path: path }, token: author
        expect(response).to have_http_status(status), path
      end
    end

    it "does not reach another folder through the version of a release" do
      release = create(:release, software: own, version: "../theirs/1.0")
      root = WarpEngine.config.file_container_path.to_s

      api_post "/releases/#{release.id}/assets", { kind: "cartridge", path: "#{root}/theirs/1.0/x.tic" }, token: author
      refused
    end

    it "moves a CI repository only between own softwares" do
      allow(WarpEngine.ci).to receive(:configured?).and_return(true)
      mine = create(:ci_repository, software: own)
      other = create(:ci_repository, software: foreign)

      api_patch "/ci_repositories/#{other.id}", { softwareId: own.id }, token: author
      refused
      api_patch "/ci_repositories/#{mine.id}", { softwareId: foreign.id }, token: author
      refused
      api_patch "/ci_repositories/#{mine.id}", { softwareId: own.id }, token: author
      expect(response).to have_http_status(:ok)
    end

    it "issues no token" do
      api_post "/application_tokens", { name: "x", scopes: %w[update] }, token: author

      refused
    end
  end

  describe "an editor" do
    it "assigns an owner, who has to exist" do
      api_patch "/softwares/#{unowned.id}", { ownerId: author.owner.id }, token: editor
      expect(response).to have_http_status(:ok)
      expect(unowned.reload.owner).to eq(author.owner)

      api_patch "/softwares/#{unowned.id}", { ownerId: 0 }, token: editor
      expect(response).to have_http_status(:unprocessable_content)

      api_patch "/softwares/#{unowned.id}", { ownerId: nil }, token: editor
      expect(unowned.reload.owner).to be_nil
    end

    it "issues a token for itself, not for others, and touches no issued one" do
      api_post "/application_tokens", { name: "mine", scopes: %w[admin:read] }, token: editor
      expect(response).to have_http_status(:created)

      api_post "/application_tokens", { name: "x", scopes: %w[admin:read], ownerId: boss.owner.id }, token: editor
      refused
      api_patch "/application_tokens/#{boss.id}", { name: "x" }, token: editor
      refused
      api_post "/application_tokens/#{boss.id}/rotate", token: editor
      refused
    end
  end

  it "issues a publishing token only to a role that may change every software" do
    use_access_control do
      role(:self_service) do
        can :read, :all
        can :create, :application_tokens
        can :update, :softwares, own: true
      end
    end
    token = token_for(:self_service)

    api_post "/application_tokens", { name: "ci", scopes: %w[update upload] }, token: token
    refused
    api_post "/application_tokens", { name: "reader", scopes: %w[admin:read] }, token: token
    expect(response).to have_http_status(:created)
  end

  describe "pairing" do
    include SyncHelpers

    before { allow(WarpEngine::Feeds::Sync).to receive(:inbound?).and_return(true) }

    it "needs the pair right, as the token of a pair publishes any software" do
      api_post "/sync_pairings", { label: "laptop" }, token: viewer
      refused
      api_post "/sync_pairings", { label: "laptop" }, token: author
      refused
      api_post "/sync_pairings", { label: "laptop" }, token: editor
      expect(response).to have_http_status(:created)
    end
  end

  describe "a tool sign-in" do
    let(:service) { WarpEngine::Access::DeviceGrantService.new }

    def approve(person, scopes)
      grant = service.request(client_name: "tool", scopes: scopes)
      service.approve_tool(user_code: grant.user_code, admin: person).application_token
    end

    it "leaves out the token scope for a role that issues none" do
      all = %w[admin:read admin:write admin:tokens]

      expect(approve(viewer.owner, all).scopes).to eq(%w[admin:read admin:write])
      expect(approve(editor.owner, all).scopes).to eq(all)
      expect { approve(viewer.owner, %w[admin:tokens]) }.to raise_error(WarpEngine::Access::DeviceGrantService::NotAllowed)
    end
  end

  it "offers over MCP only the tools of the role" do
    names = lambda do |token|
      WarpEngine::Admin::Api::Mcp.operations_for(WarpEngine::Admin::Api::Principal.from_token(token)).map(&:key)
    end

    expect(names.call(viewer)).to include("softwares.list").and(satisfy { |keys| keys.exclude?("softwares.update") })
    expect(names.call(author)).to include("softwares.update").and(satisfy { |keys| keys.exclude?("files.delete") })
  end
end
