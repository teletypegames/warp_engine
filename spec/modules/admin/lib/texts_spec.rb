require "rails_helper"

RSpec.describe "The texts of the admin" do
  def flat(tree, path = [])
    tree.each_with_object({}) do |(key, value), texts|
      value.is_a?(Hash) ? texts.merge!(flat(value, path + [ key ])) : texts[(path + [ key ]).join(".")] = value
    end
  end

  def texts(locale) = YAML.load_file(WarpEngine::Engine.root.join("config/locales/#{locale}.yml")).fetch(locale)

  let(:english) { texts("en") }
  let(:hungarian) { texts("hu") }

  it "are the same keys with the same arguments in both languages" do
    en, hu = [ english, hungarian ].map { |tree| flat(tree["warp_engine"]) }
    arguments = ->(text) { text.scan(/%\{\w+\}/).uniq.sort }

    expect(hu.keys).to match_array(en.keys)
    expect(en.keys.reject { |key| arguments.call(en[key]) == arguments.call(hu[key]) }).to eq([])
  end

  it "name every scope and sidebar in both languages" do
    %w[scopes sidebars].each do |kind|
      expect(hungarian["active_admin"][kind].keys).to include(*english["active_admin"][kind].keys)
    end
  end

  it "cover every key the code asks for by name" do
    root = WarpEngine::Engine.root
    files = root.glob("app/**/*.{rb,erb,arb}")
    asked = files.flat_map { |file| file.read.scan(/Admin\.t\(\s*"([\w.]+)"/).flatten }
    asked += root.join("app/modules/admin/services/sys_info_service.rb").read.scan(/\bt\("([\w.]+)"/).flatten
    known = flat(english.dig("warp_engine", "admin")).keys
    known += known.map { |key| key.rpartition(".").first }

    expect(asked.uniq - known - [ "softwares.queued" ]).to eq([])
  end

  describe "WarpEngine::Admin.t" do
    it "reads the language of the request" do
      expect(WarpEngine::Admin.t("menu.catalog")).to eq("Catalog")
      expect(I18n.with_locale(:hu) { WarpEngine::Admin.t("menu.catalog") }).to eq("Katalógus")
    end

    it "falls back to the English text, or to the default it is given" do
      allow(I18n).to receive(:available_locales).and_return(%i[en hu de])

      expect(I18n.with_locale(:de) { WarpEngine::Admin.t("menu.catalog") }).to eq("Catalog")
      expect(WarpEngine::Admin.t("transports.own.host", default: "Own host")).to eq("Own host")
    end

    it "escapes the arguments of an HTML text" do
      text = WarpEngine::Admin.t("software_feed.off_html", feed: "<b>")

      expect(text).to be_html_safe
      expect(text).to include("&lt;b&gt;")
    end
  end
end
