require "rails_helper"

RSpec.describe WarpEngine::Languages do
  it "is English alone by default" do
    expect(described_class.available).to eq(%w[en])
    expect(described_class.default).to eq("en")
  end

  it "makes the first language the default" do
    WarpEngine.config.locales = %i[hu en]

    expect(described_class.default).to eq("hu")
    expect(WarpEngine::Catalog::Tags.find(:status).label).to eq("Állapot")
    expect(described_class.resolve(nil)).to eq("hu")
    expect(described_class.resolve("en_GB")).to eq("en")
  end

  it "refuses an empty list and a malformed code" do
    expect { WarpEngine.config.locales = [] }.to raise_error(ArgumentError, /at least one/)
    expect { WarpEngine.config.locales = [ "english!" ] }.to raise_error(ArgumentError, /not a language code/)
  end

  it "refuses a tag text in a language the catalog does not have" do
    declare = -> { WarpEngine.config.tag(:origin, label: { en: "Origin", hu: "Eredet" }) { value :fan, label: "Fan" } }

    expect { declare.call }.to raise_error(ArgumentError, /hu, not a language of the catalog/)
  end

  it "holds a badge label to its length in every language" do
    WarpEngine.config.locales = %w[en hu]
    declare = -> { WarpEngine.config.tag(:origin, label: "Origin") { value :fan, label: { en: "Fan", hu: "Rajongói feldolgozás" } } }

    expect { declare.call }.to raise_error(ArgumentError, /longer than 14/)
  end

  it "writes the same file name whatever the locale of the request" do
    names = %i[en hu].map { |locale| I18n.with_locale(locale) { WarpEngine::Names.normalize("Árvíztűrő") } }

    expect(names).to eq(%w[ARVIZTURO ARVIZTURO])
  end
end
