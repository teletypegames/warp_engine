require "rails_helper"

RSpec.describe WarpEngine::Catalog::DownloadRepository do
  let(:software) { create(:software, name: "rabbit") }
  let(:release) { create(:release, software: software) }
  let!(:recent) { create(:download, release: release, file_path: "rabbit/a.tic", feed: "tic80") }
  let!(:old) { create(:download, release: release, file_path: "rabbit/b.tic", created_at: 2.months.ago) }

  it "counts the downloads" do
    expect(described_class.count).to eq(2)
    expect(described_class.count_since(1.day.ago)).to eq(1)
    expect(described_class.count_of_software(software)).to eq(2)
    expect(described_class.counts_by_file_path(%w[rabbit/a.tic])).to eq("rabbit/a.tic" => 1)
    expect(described_class.kept_counts_by_release([ release.id ])).to eq(release.id => 2)
    expect(described_class.with_software.group("softwares.name").count).to eq("rabbit" => 2)
  end

  it "reads the kept downloads, the ones of a release and the feeds" do
    old.soft_delete!

    expect(described_class.kept).to eq([ recent ])
    expect(described_class.all).to contain_exactly(recent, old)
    expect(described_class.find_kept(recent.id)).to eq(recent)
    expect { described_class.find_kept(old.id) }.to raise_error(ActiveRecord::RecordNotFound)
    expect(described_class.of_release(release.id)).to contain_exactly(recent, old)
    expect(described_class.feeds).to eq(%w[tic80])
  end

  it "moves the file paths of a file and of a folder" do
    nested = create(:download, file_path: "rabbit/sub/c.tic")

    described_class.move_file_path("rabbit/a.tic", "hare/a.tic")
    described_class.move_file_path("rabbit/sub", "hare/sub")

    expect(recent.reload.file_path).to eq("hare/a.tic")
    expect(nested.reload.file_path).to eq("hare/sub/c.tic")
  end
end
