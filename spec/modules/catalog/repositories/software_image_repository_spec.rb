require "rails_helper"

RSpec.describe WarpEngine::Catalog::SoftwareImageRepository do
  it "creates and finds the images of a software" do
    software = create(:software)
    image = described_class.create!(software: software, image: create(:image), origin: "local")

    expect(described_class.find(image.id)).to eq(image)
    expect(described_class.transaction { described_class.exists?(id: image.id) }).to be(true)
  end
end
