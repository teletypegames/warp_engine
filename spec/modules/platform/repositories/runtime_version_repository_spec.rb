require "rails_helper"

RSpec.describe WarpEngine::Platform::RuntimeVersionRepository do
  def version(number, name: "emulatorjs", size: 10)
    WarpEngine::Platform::RuntimeVersion.create!(name: name, version: number, source: "upload",
                                                 path: "_runtimes/#{name}-#{number}", size_bytes: size)
  end

  describe ".current_for" do
    it "returns the chosen version, or the newest installed one without a choice" do
      old = version("1.0")
      newest = version("2.0")

      expect(described_class.current_for(double(name: "emulatorjs", chosen_version: "1.0"))).to eq(old)
      expect(described_class.current_for(double(name: "emulatorjs", chosen_version: nil))).to eq(newest)
      expect(described_class.current_for(double(name: "emulatorjs", chosen_version: "3.0"))).to be_nil
    end
  end

  it "finds the installed versions and leaves out deleted ones" do
    installed = version("1.0")
    deleted = version("2.0")
    deleted.soft_delete!

    expect(described_class.find_kept(installed.id)).to eq(installed)
    expect { described_class.find_kept(deleted.id) }.to raise_error(ActiveRecord::RecordNotFound)
    expect(described_class.find_installed("emulatorjs", "1.0")).to eq(installed)
    expect(described_class.find_installed("emulatorjs", "2.0")).to be_nil
    expect(described_class.find_or_initialize("emulatorjs", "2.0")).to eq(deleted)
    expect(described_class.find_or_initialize("emulatorjs", "3.0")).to be_new_record
  end

  it "lists, orders and totals the installed versions" do
    old = version("1.0", size: 10)
    newest = version("2.0", size: 5)
    other = version("1.0", name: "tic80", size: 1)

    expect(described_class.installed).to contain_exactly(old, newest, other)
    expect(described_class.installed(name: "tic80")).to contain_exactly(other)
    expect(described_class.newest_first("emulatorjs").to_a).to eq([ newest, old ])
    expect(described_class.unbound([ newest.id ])).to contain_exactly(old, other)
    expect(described_class.totals).to eq(versions: 3, runtimes: 2, size_bytes: 16)
  end
end
