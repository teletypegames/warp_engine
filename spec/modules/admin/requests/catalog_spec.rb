require "rails_helper"
require_relative "../../../support/admin_api_helpers"

RSpec.describe "Admin API catalog", type: :request do
  include AdminApiHelpers

  describe "softwares" do
    it "lists a page at a time with the paging in meta" do
      create_list(:software, 3)
      admin_config.page_size = 2

      api_get "/softwares"

      expect(json["data"].size).to eq(2)
      expect(json["meta"]).to eq("page" => 1, "perPage" => 2, "total" => 3, "totalPages" => 2, "nextPage" => 2)

      api_get "/softwares", params: { page: 2 }
      expect(json["data"].size).to eq(1)
      expect(json["meta"]["nextPage"]).to be_nil
    end

    it "caps the page size at the host's ceiling" do
      admin_config.max_page_size = 5

      api_get "/softwares", params: { perPage: 500 }

      expect(json["meta"]["perPage"]).to eq(5)
    end

    it "filters like the admin does and leaves the soft-deleted out" do
      create(:software, name: "alpha", title: "Alpha", platform: "love", highlighted: true)
      create(:software, name: "beta", title: "Beta", platform: "tic80")
      create(:software, name: "gone", title: "Gone", deleted_at: Time.current)

      api_get "/softwares", params: { platform: "love" }
      expect(json["data"].map { |s| s["name"] }).to eq(%w[alpha])

      api_get "/softwares", params: { q: "bet" }
      expect(json["data"].map { |s| s["name"] }).to eq(%w[beta])

      api_get "/softwares", params: { highlighted: "false" }
      expect(json["data"].map { |s| s["name"] }).to eq(%w[beta])

      api_get "/softwares", params: { title: "ph" }
      expect(json["data"].map { |s| s["name"] }).to eq(%w[alpha])
    end

    it "sorts by an allowed key, and refuses another" do
      create(:software, name: "b", title: "B")
      create(:software, name: "a", title: "A")

      api_get "/softwares", params: { sort: "-title" }
      expect(json["data"].map { |s| s["title"] }).to eq(%w[B A])

      api_get "/softwares", params: { sort: "author" }
      expect(response).to have_http_status(:bad_request)
    end

    it "creates, shows, changes and deletes one" do
      api_post "/softwares", { name: "newgame", title: "New Game", platform: "tic80", status: "demo",
                               category: "puzzle", desc: "Short" }
      expect(response).to have_http_status(:created)
      id = json["data"]["id"]
      expect(json["data"]).to include("name" => "newgame", "status" => "demo", "category" => "puzzle")
      expect(WarpEngine::Catalog::Software.find(id).tags(builtin: true)).to include("status" => "demo", "category" => "puzzle")

      api_patch "/softwares/#{id}", { title: "Renamed", highlighted: true }
      expect(json["data"]).to include("title" => "Renamed", "highlighted" => true, "name" => "newgame")

      api_get "/softwares/#{id}"
      expect(json["data"]["title"]).to eq("Renamed")

      api_delete "/softwares/#{id}"
      expect(response).to have_http_status(:no_content)
      expect(WarpEngine::Catalog::Software.find(id)).to be_discarded

      api_get "/softwares/#{id}"
      expect(response).to have_http_status(:not_found)

      api_post "/softwares", { name: "newgame", title: "Back", platform: "tic80" }
      expect(response).to have_http_status(:created)
      expect(json["data"]).to include("id" => id, "title" => "Back")
      expect(WarpEngine::Catalog::Software.find(id)).not_to be_discarded
    end

    it "reads and sets the platform variant of a software" do
      api_post "/softwares", { name: "gogui", title: "Go GUI", platform: "golang", app: "gui" }
      expect(response).to have_http_status(:created)
      expect(json["data"]["app"]).to eq("gui")

      api_patch "/softwares/#{json["data"]["id"]}", { app: "cli" }
      expect(json["data"]["app"]).to eq("cli")

      api_post "/softwares", { name: "tictac", title: "Tic", platform: "tic80" }
      expect(json["data"]["app"]).to be_nil
    end

    it "answers a failed validation with 422 and the fields" do
      create(:software, name: "taken")

      api_post "/softwares", { name: "taken", title: "", platform: "amiga" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]).to eq("Validation failed")
      expect(json["details"].keys).to include("name", "title", "platform")
    end

    it "ignores fields the API does not take" do
      api_post "/softwares", { name: "sly", title: "Sly", platform: "tic80", ownerId: 99, deletedAt: Time.current }

      software = WarpEngine::Catalog::Software.find(json["data"]["id"])
      expect(software.owner_id).to be_nil
      expect(software.deleted_at).to be_nil
    end

    it "includes what belongs to a software when asked" do
      software = create(:software)
      release = create(:release, software: software, version: "1.0")
      release.release_assets.create!(kind: "package", path: "/softwares/x.tic")
      software.links.create!(label: "Repo", url: "https://example.org")

      api_get "/softwares/#{software.id}", params: { include: "releases,links,images" }

      expect(json["data"]["releases"].first["assets"].first["kind"]).to eq("package")
      expect(json["data"]["links"].first["label"]).to eq("Repo")
      expect(json["data"]["images"]).to eq([])

      api_get "/softwares/#{software.id}", params: { include: "everything" }
      expect(response).to have_http_status(:bad_request)
    end

    it "answers 404 for a missing or soft-deleted software" do
      gone = create(:software, deleted_at: Time.current)

      api_get "/softwares/#{gone.id}"
      expect(response).to have_http_status(:not_found)

      api_get "/softwares/0"
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "releases and assets" do
    let(:software) { create(:software, platform: "tic80") }

    it "adds a release, an asset to it, and removes both" do
      api_post "/softwares/#{software.id}/releases", { version: "2.0" }
      expect(response).to have_http_status(:created)
      release_id = json["data"]["id"]

      api_post "/releases/#{release_id}/assets", { kind: "package", path: "/softwares/game-2.0.tic" }
      expect(response).to have_http_status(:created)
      asset_id = json["data"]["id"]

      api_get "/releases/#{release_id}/assets"
      expect(json["data"].map { |a| a["kind"] }).to eq(%w[package])

      api_patch "/assets/#{asset_id}", { path: "/softwares/game-2.0b.tic" }
      expect(json["data"]["path"]).to eq("/softwares/game-2.0b.tic")

      api_get "/softwares/#{software.id}/releases"
      expect(json["data"].first["assets"].size).to eq(1)

      api_delete "/assets/#{asset_id}"
      expect(response).to have_http_status(:no_content)
      expect(WarpEngine::Catalog::ReleaseAsset.find(asset_id)).to be_discarded

      api_delete "/releases/#{release_id}"
      expect(WarpEngine::Catalog::Release.find(release_id)).to be_discarded
      api_get "/releases/#{release_id}"
      expect(response).to have_http_status(:not_found)

      api_post "/softwares/#{software.id}/releases", { version: "2.0" }
      expect(response).to have_http_status(:created)
      expect(json["data"]["id"]).to eq(release_id)
    end

    it "refuses a duplicate version" do
      create(:release, software: software, version: "1.0")

      api_post "/softwares/#{software.id}/releases", { version: "1.0" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["details"]).to have_key("version")
    end

    it "refuses an html asset for a download-only platform" do
      allow_any_instance_of(WarpEngine::Platform).to receive(:expected_kinds).and_return(%w[package])
      release = create(:release, software: create(:software, platform: "c64"))

      api_post "/releases/#{release.id}/assets", { kind: "html", path: "/softwares/g/html" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["details"]["kind"].first).to include("download only")
    end
  end

  describe "links" do
    it "adds, changes and removes one" do
      software = create(:software)

      api_post "/softwares/#{software.id}/links", { label: "Itch", url: "https://itch.io/x" }
      id = json["data"]["id"]

      api_patch "/links/#{id}", { label: "itch.io" }
      expect(json["data"]["label"]).to eq("itch.io")

      api_get "/softwares/#{software.id}/links"
      expect(json["data"].size).to eq(1)

      api_delete "/links/#{id}"
      expect(WarpEngine::Catalog::SoftwareLink.find(id)).to be_discarded
    end
  end

  describe "store updates" do
    before { WarpEngine.config.storefront(:csdb, label: "CSDb", url: "https://csdb.dk", track_updates: true) }
    after { WarpEngine.config.storefronts.clear }

    it "lists the due store links, ticks one off with the release seen and takes it back" do
      software = create(:software, name: "hexium")
      release = create(:release, software: software, version: "1.0")
      api_post "/softwares/#{software.id}/links", { label: "CSDb", url: "https://csdb.dk/r/1", kind: "store", storefront: "csdb" }
      link_id = json["data"]["id"]
      expect(json["data"]).to include("trackUpdates" => true, "carriedReleaseId" => nil, "updated" => false)

      api_get "/store_updates"
      expect(json["data"].map { |row| [ row["linkId"], row["latestVersion"], row["updated"] ] }).to eq([ [ link_id, "1.0", false ] ])

      api_post "/links/#{link_id}/carried", { releaseId: release.id + 1000 }
      expect(response).to have_http_status(:conflict)

      api_post "/links/#{link_id}/carried", { releaseId: release.id }
      expect(json["data"]).to include("carriedVersion" => "1.0", "updated" => true)

      api_get "/store_updates"
      expect(json["data"]).to eq([])
      api_get "/store_updates", params: { all: true }
      expect(json["data"].size).to eq(1)

      api_delete "/links/#{link_id}/carried"
      expect(json["data"]).to include("carriedReleaseId" => nil, "updated" => false)
    end
  end

  describe "image library" do
    it "lists, renames and deletes images, and keeps one in use" do
      used = create(:image, original_filename: "cover.png")
      spare = create(:image, original_filename: "spare.png")
      create(:software).software_images.create!(image: used, position: 1)

      api_get "/images", params: { q: "cov" }
      expect(json["data"].map { |i| [ i["id"], i["name"], i["softwares"] ] }).to eq([ [ used.id, "cover.png", 1 ] ])

      api_patch "/images/#{spare.id}", { name: "box-art.png" }
      expect(json["data"]).to include("name" => "box-art.png", "url" => "/api/image/#{spare.id}")
      expect(spare.reload.original_filename).to eq("box-art.png")

      api_patch "/images/#{spare.id}", { name: " " }
      expect(response).to have_http_status(:unprocessable_content)

      api_delete "/images/#{used.id}"
      expect(response).to have_http_status(:conflict)

      api_delete "/images/#{spare.id}"
      expect(response).to have_http_status(:no_content)
      expect(Image.exists?(spare.id)).to be(false)
    end

    it "uploads an image under a given name" do
      upload = Rack::Test::UploadedFile.new(StringIO.new("png"), "image/png", original_filename: "raw.png")

      post "/api/admin/v2/images", params: { file: upload, name: "Hero.png" }, headers: auth

      expect(response).to have_http_status(:created)
      expect(json["data"]).to include("name" => "Hero.png", "softwares" => 0)
    end

    it "answers 404 for an unknown image" do
      api_get "/images/0"
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "software images" do
    let(:software) { create(:software) }

    it "links a library image, makes it the default and unlinks it" do
      first = create(:image)
      second = create(:image)

      api_post "/softwares/#{software.id}/images", { imageId: first.id, isDefault: true }
      first_id = json["data"]["id"]
      expect(json["data"]).to include("position" => 1, "isDefault" => true, "url" => "/api/image/#{first.id}")

      api_post "/softwares/#{software.id}/images", { imageId: second.id }
      second_id = json["data"]["id"]
      expect(json["data"]["position"]).to eq(2)

      api_patch "/software_images/#{second_id}", { isDefault: true }
      api_get "/softwares/#{software.id}/images"
      expect(json["data"].map { |i| [ i["id"], i["isDefault"] ] }).to eq([ [ first_id, false ], [ second_id, true ] ])

      api_delete "/software_images/#{first_id}"
      expect(WarpEngine::Catalog::SoftwareImage.exists?(first_id)).to be(false)
    end

    it "uploads a new image into the library" do
      upload = Rack::Test::UploadedFile.new(StringIO.new("png"), "image/png", original_filename: "cover.png")

      post "/api/admin/v2/softwares/#{software.id}/images/upload", params: { file: upload, isDefault: "true" },
                                                                  headers: auth

      expect(response).to have_http_status(:created)
      conform!
      image = Image.find(json["data"]["imageId"])
      expect(image.original_filename).to eq("cover.png")
      expect(json["data"]["isDefault"]).to be(true)
    end

    it "refuses an image that is not in the library" do
      api_post "/softwares/#{software.id}/images", { imageId: 0 }

      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "additional resources" do
    let(:software) { create(:software) }
    let(:extra) do
      WarpEngine::Feeds::AdditionalResource.new(
        subject: :software, association: :links, label: "Links", permitted: %i[id label url _destroy],
        fields: ->(form) { form },
        api_schema: { type: "object", properties: { id: { type: "integer" }, label: { type: "string" },
                                                    url: { type: "string" } } }
      )
    end

    around do |example|
      previous = WarpEngine.config.additional_resources
      WarpEngine.config.additional_resources = [ extra ]
      example.run
      WarpEngine.config.additional_resources = previous
    end

    it "reads and replaces an extra through nested attributes" do
      link = software.links.create!(label: "Old", url: "https://old.example")

      api_patch "/softwares/#{software.id}/extras/links",
                { value: [ { id: link.id, _destroy: true }, { label: "New", url: "https://new.example" } ] }
      expect(response).to have_http_status(:ok)
      expect(json["data"]["value"].map { |l| l["label"] }).to eq(%w[New])
      expect(link.reload).to be_discarded

      api_get "/softwares/#{software.id}/extras/links"
      expect(json["data"]).to include("association" => "links", "multiple" => true)

      api_get "/softwares/#{software.id}", params: { include: "extras" }
      expect(json["data"]["extras"]["links"].first["label"]).to eq("New")
    end

    it "answers 404 for an extra without an API schema, or an unknown one" do
      api_get "/softwares/#{software.id}/extras/software_images"

      expect(response).to have_http_status(:not_found)
    end

    it "refuses a value of the wrong shape" do
      api_patch "/softwares/#{software.id}/extras/links", { value: { label: "x" } }

      expect(response).to have_http_status(:bad_request)
    end

    it "has no extras at all where no extra has an API schema" do
      WarpEngine.config.additional_resources = []

      api_get "/softwares/#{software.id}/extras/links"

      expect(response).to have_http_status(:not_found)
    end
  end
end
