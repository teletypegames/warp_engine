require "rails_helper"
require "tmpdir"
require "zlib"

RSpec.describe WarpEngine::Feeds::Directory::Builder do
  let(:container) { Dir.mktmpdir }
  let(:directory_path) { File.join(container, "directories/C64") }
  let(:definition) { { key: "c64", type: "directory", platform: "c64", kind: "package", path: "directories/C64", extension: ".PRG", name_length: 16 } }
  let(:directory) { WarpEngine::Feeds.all.last }

  before do
    allow(WarpEngine.config).to receive_messages(file_container_path: container, feeds: [ definition ])
    allow(WarpEngine::Feeds).to receive(:refresh)
    WarpEngine::Catalog::SoftwareStatusRepository.seed_defaults!
  end

  after { FileUtils.rm_rf(container) }

  def publish(name, version, content: "#{name}-#{version}", platform: "c64", status: "released", kind: "package", ext: ".prg", **attributes)
    software = WarpEngine::Catalog::Software.find_by(name: name) ||
               create(:software, name: name, title: name.titleize, platform: platform, status: status, **attributes)
    path = File.join(container, "#{name}-#{version}#{ext}")
    File.binwrite(path, content)
    release = create(:release, software: software, version: version)
    WarpEngine::Catalog::ReleaseAsset.create!(release: release, kind: kind, path: path)
    software
  end

  def index_lines = File.readlines(File.join(directory_path, "INDEX.TXT"), chomp: true)

  def sync = described_class.new(directory).sync!

  it "puts the latest release of every listed title on the directory, without a version in the name" do
    publish("ariadne", "1.0.0", directory_name: "ARIADNE")
    publish("ariadne", "1.1.0", content: "newer", directory_name: "ARIADNE")
    publish("rabbit", "1.0.0")

    sync

    expect(Dir.children(directory_path)).to contain_exactly("INDEX.TXT", "ARIADNE.PRG", "RABBIT.PRG")
    expect(File.binread(File.join(directory_path, "ARIADNE.PRG"))).to eq("newer")
    expect(index_lines.first).to eq(WarpEngine::Feeds::Directory::IndexFile::HEADER)
    expect(index_lines[1]).to eq("ARIADNE.PRG|1.1.0|5|#{format('%08x', Zlib.crc32('newer'))}|Ariadne|dev||||")
  end

  it "lists the category of each title after the description" do
    publish("we-c64", "1.0.0", category: "tool", desc: "The store.")

    sync

    expect(index_lines[1]).to end_with("|The store.|tool||")
  end

  it "lists the abbreviations of the named tags at the end of the line" do
    WarpEngine.config.tag(:origin, label: "Origin") { value :original, label: "Original idea", abbr: "ORIG" }
    WarpEngine.config.tag(:content, label: "Content") { value :ai_assisted, label: "AI-assisted content", badge_label: "AI-assisted", abbr: "AI/H" }
    publish("ariadne", "1.0.0", desc: "Co-op.", tags: { content: "ai_assisted", origin: "original" })

    sync

    expect(index_lines.first).to end_with("|preview|tags")
    expect(index_lines[1]).to end_with("|Co-op.|||ORIG AI/H")
  ensure
    WarpEngine.config.tags.clear
  end

  context "with previews" do
    let(:definition) { super().merge(preview: "c64") }

    def picture(software, color: ChunkyPNG::Color.rgb(0x35, 0x28, 0x79))
      path = File.join(container, "#{software.name}-#{color}.png")
      image = ChunkyPNG::Image.new(384, 272, ChunkyPNG::Color::BLACK)
      (35...235).each { |y| (32...352).each { |x| image[x, y] = color } }
      image.save(path)
      record = Image.create!(filename: File.basename(path), original_filename: "shot.png")
      allow_any_instance_of(Image).to receive(:file_path) { |img| File.join(container, img.filename) }
      WarpEngine::Catalog::SoftwareImage.create!(software: software, image_id: record.id, is_default: true)
    end

    it "writes the preview of a title with an image beside it and names it in the line" do
      picture(publish("ariadne", "1.0.0", directory_name: "ARIADNE"))
      publish("rabbit", "1.0.0")

      sync

      expect(Dir.children(directory_path)).to contain_exactly("INDEX.TXT", "ARIADNE.PRG", "ARIADNE.PVW", "RABBIT.PRG")
      expect(index_lines[1]).to end_with("||ARIADNE.PVW|")
      expect(index_lines[2]).to end_with("|||")
      expect(File.binread(File.join(directory_path, "ARIADNE.PVW")).bytesize).to eq(3 + 1000 + 8000)
    end

    it "keeps the preview across syncs and removes it with its title" do
      software = publish("ariadne", "1.0.0", directory_name: "ARIADNE")
      picture(software)
      sync
      sync

      expect(Dir.children(directory_path)).to include("ARIADNE.PVW")

      software.update!(status: "archived")
      WarpEngine::Catalog::SoftwareStatus.find_by!(key: "archived").update!(default_visible: false)
      sync

      expect(Dir.children(directory_path)).to contain_exactly("INDEX.TXT")
    end

    it "lists the title without a preview when its image cannot be read" do
      software = publish("ariadne", "1.0.0", directory_name: "ARIADNE")
      picture(software)
      File.write(Dir.glob(File.join(container, "ariadne-*.png")).first, "not a png")

      sync

      expect(Dir.children(directory_path)).to contain_exactly("INDEX.TXT", "ARIADNE.PRG")
      expect(index_lines[1]).to end_with("|||")
    end
  end

  it "leaves out other platforms, hidden statuses, gated titles and titles without the asset" do
    publish("ariadne", "1.0.0")
    publish("plusfour", "1.0.0", platform: "plus4")
    publish("hidden", "1.0.0", status: "demo")
    publish("nocart", "1.0.0", kind: "html")
    WarpEngine::Catalog::SoftwareStatus.find_by!(key: "demo").update!(default_visible: false)

    entries, skipped = described_class.new(directory).plan

    expect(entries.map(&:file)).to eq([ "ARIADNE.PRG" ])
    expect(skipped.map(&:to_s)).to eq([ "nocart: no package asset in any release" ])
  end

  it "skips a title whose program is a disk image, not a file of the directory's extension" do
    publish("ariadne", "1.0.0")
    publish("prypjat", "1.0.0", ext: ".d64")

    entries, skipped = described_class.new(directory).plan

    expect(entries.map(&:file)).to eq([ "ARIADNE.PRG" ])
    expect(skipped.map(&:to_s)).to eq([ "prypjat: the package is a .D64, not a .PRG" ])
  end

  context "with a disk directory beside it" do
    let(:disks) { { key: "c64_disks", type: "directory", platform: "c64", kind: "package", path: "directories/C64DISK", extension: ".D64" } }

    before { allow(WarpEngine.config).to receive(:feeds).and_return([ definition, disks ]) }

    def directory_named(key) = WarpEngine::Feeds.all.find { |feed| feed.key == key }

    it "reports a disk image as on the other directory, not as left out" do
      publish("ariadne", "1.0.0")
      publish("prypjat", "1.0.0", ext: ".d64")
      prg = directory_named("c64")

      left_out, elsewhere = prg.split_skipped(prg.plan.last)

      expect(left_out).to be_empty
      expect(elsewhere.map { |skip, holder| [ skip.software.name, holder ] }).to eq([ [ "prypjat", "c64_disks" ] ])
      expect(prg.report).to include("  other   prypjat: on the c64_disks directory")
      expect(prg.report.grep(/skipped/)).to be_empty
      expect(directory_named("c64_disks").plan.first.map(&:file)).to eq([ "PRYPJAT.D64" ])
    end

    it "still leaves out a title no directory of the platform holds" do
      publish("nocart", "1.0.0", kind: "source", ext: ".zip")
      prg = directory_named("c64")

      left_out, elsewhere = prg.split_skipped(prg.plan.last)

      expect(left_out.map(&:to_s)).to eq([ "nocart: no package asset in any release" ])
      expect(elsewhere).to be_empty
    end
  end

  it "skips a gated title" do
    publish("ariadne", "1.0.0")
    policy = WarpEngine::Access::Policy::Open.new
    allow(policy).to receive(:access_for).and_return(WarpEngine::Access.new(gated: true))
    allow(WarpEngine).to receive(:access_policy).and_return(policy)

    entries, skipped = described_class.new(directory).plan

    expect(entries).to be_empty
    expect(skipped.map(&:reason)).to eq([ "gated" ])
  end

  it "follows the directory's own statuses when it names them" do
    publish("ariadne", "1.0.0", status: "development")
    definition[:statuses] = [ "released" ]

    expect(described_class.new(directory).plan.first).to be_empty
  end

  it "derives the name from the software name when no directory name is set, and truncates it" do
    publish("thread-of-ariadne", "1.0.0")

    expect(described_class.new(directory).plan.first.map(&:file)).to eq([ "THREAD-OF-AR.PRG" ])
  end

  it "keeps the first title when two would share a name" do
    publish("rabbit", "1.0.0")
    publish("rabbit_", "1.0.0")

    entries, skipped = described_class.new(directory).plan

    expect(entries.map { |entry| entry.software.name }).to eq([ "rabbit" ])
    expect(skipped.map(&:to_s)).to eq([ "rabbit_: RABBIT.PRG is taken by rabbit" ])
  end

  it "writes ASCII lines of at most 255 bytes, with the separators taken out" do
    publish("ariadne", "1.0.0", title: "Ariadné | fonala", desc: "Line one\nline two #{'x' * 400}")

    sync

    line = index_lines[1]
    expect(line.bytesize).to eq(255)
    expect(line).to start_with("ARIADNE.PRG|1.0.0|")
    expect(line).to include("|Ariadne fonala|dev|Line one line two x")
    expect(line).to be_ascii_only
  end

  it "removes what left the catalog, after the index is replaced" do
    publish("ariadne", "1.0.0")
    rabbit = publish("rabbit", "1.0.0")
    sync

    rabbit.soft_delete!
    result = sync

    expect(result.removed).to eq([ "RABBIT.PRG" ])
    expect(Dir.children(directory_path)).to contain_exactly("INDEX.TXT", "ARIADNE.PRG")
    expect(index_lines.size).to eq(2)
  end

  it "does nothing the second time" do
    publish("ariadne", "1.0.0")
    sync

    result = sync

    expect(result).not_to be_changed
  end

  it "copies a file again when the source is newer than the directory copy" do
    publish("ariadne", "1.0.0", content: "aaaa")
    sync
    target = File.join(directory_path, "ARIADNE.PRG")
    File.utime(Time.now - 60, Time.now - 60, target)
    File.binwrite(File.join(container, "ariadne-1.0.0.prg"), "bbbb")

    result = sync

    expect(result.written.map(&:file)).to eq([ "ARIADNE.PRG" ])
    expect(File.binread(target)).to eq("bbbb")
    expect(index_lines[1]).to include(format("%08x", Zlib.crc32("bbbb")))
  end

  it "keeps the old directory when a copy fails" do
    publish("ariadne", "1.0.0")
    sync
    before = File.read(File.join(directory_path, "INDEX.TXT"))
    publish("ariadne", "1.1.0")
    allow(File).to receive(:rename).and_call_original
    allow(File).to receive(:rename).with(/ARIADNE\.PRG\.NEW\z/, anything).and_raise(Errno::ENOSPC)

    expect { sync }.to raise_error(Errno::ENOSPC)
    expect(File.read(File.join(directory_path, "INDEX.TXT"))).to eq(before)
    expect(Dir.children(directory_path)).to contain_exactly("INDEX.TXT", "ARIADNE.PRG")
  end

  it "changes nothing on disk in a dry run" do
    publish("ariadne", "1.0.0")

    result = described_class.new(directory).sync!(dry_run: true)

    expect(result.written.map(&:file)).to eq([ "ARIADNE.PRG" ])
    expect(File.exist?(directory_path)).to be(false)
  end

  describe "refreshing on change" do
    before { allow(WarpEngine::Feeds).to receive(:refresh).and_call_original }

    around do |example|
      adapter = ActiveJob::Base.queue_adapter
      ActiveJob::Base.queue_adapter = :inline
      example.run
    ensure
      ActiveJob::Base.queue_adapter = adapter
    end

    it "fills the directory when a release is published" do
      software = create(:software, name: "ariadne", title: "Ariadne", platform: "c64", status: "released")
      folder = FileUtils.mkdir_p(File.join(container, "ariadne", "1.0.0")).first
      File.binwrite(File.join(folder, "ariadne-1.0.0.prg"), "prg")
      Zip::File.open(File.join(folder, "ariadne-1.0.0.html.zip"), Zip::File::CREATE) do |zip|
        zip.get_output_stream("index.html") { |io| io.write("<html></html>") }
      end
      File.write(File.join(folder, "ariadne-1.0.0.metadata.json"),
                 { name: "ariadne", title: "Ariadne", directory_name: "ARIADNE" }.to_json)

      WarpEngine::Publish::PublishService.new.publish(
        WarpEngine::Publish::PublishInputDto.new(platform: "c64", name: "ariadne", version: "1.0.0")
      )

      expect(software.reload.directory_name).to eq("ARIADNE")
      expect(index_lines.last).to start_with("ARIADNE.PRG|1.0.0|3|")
    end

    it "follows a status change and a soft delete" do
      software = publish("ariadne", "1.0.0")
      expect(index_lines.size).to eq(2)

      software.update!(status: "demo")
      WarpEngine::Catalog::SoftwareStatus.find_by!(key: "demo").update!(default_visible: false)
      expect(index_lines.size).to eq(1)

      software.update!(status: "released")
      expect(index_lines.size).to eq(2)

      software.releases.first.soft_delete!
      expect(index_lines.size).to eq(1)
    end

    it "does not let a failing directory break the save" do
      allow(described_class).to receive(:new).and_raise(Errno::EACCES)

      expect { publish("ariadne", "1.0.0") }.not_to raise_error
    end

    it "writes nothing when no directory is configured" do
      allow(WarpEngine.config).to receive(:feeds).and_return([])

      publish("ariadne", "1.0.0")

      expect(File.exist?(directory_path)).to be(false)
    end
  end
end

RSpec.describe WarpEngine::Feeds::Directory::Builder, "on a folders directory" do
  let(:container) { Dir.mktmpdir }
  let(:directory_path) { File.join(container, "directories/APPS") }
  let(:definition) { { key: "apps", type: "directory", platform: "dos", kind: %w[package win_x86], layout: "folders", path: "directories/APPS" } }
  let(:directory) { WarpEngine::Feeds.all.last }
  let(:dos_block) do
    { folder: "WEDOS", files: %w[WEDOS.EXE WEDOS.CFG README.md], settings: %w[WEDOS.CFG],
      store_name: "WEDOS Store", store_description: "Installs DOS programs.",
      win32_folder: "WEDOSW", win32_store_name: "WEDOS for Windows" }
  end

  before do
    allow(WarpEngine.config).to receive_messages(file_container_path: container, feeds: [ definition ])
    allow(WarpEngine::Feeds).to receive(:refresh)
    WarpEngine::Catalog::SoftwareStatusRepository.seed_defaults!
  end

  after { FileUtils.rm_rf(container) }

  def zip(path, folder, files)
    Zip::File.open(path, create: true) do |archive|
      files.each { |name, content| archive.get_output_stream("#{folder}/#{name}") { |io| io.write(content) } }
    end
  end

  def publish(version, dos: dos_block, exe: "MZ#{version}", win32: true, name: "we-dos")
    software = WarpEngine::Catalog::Software.find_by(name: name) ||
               create(:software, name: name, title: name.upcase, platform: "dos", status: "released")
    release = create(:release, software: software, version: version)
    package = File.join(container, "#{name}-#{version}.zip")
    zip(package, "WEDOS", "WEDOS.EXE" => exe, "WEDOS.CFG" => "PATH=/APPS\r\n", "README.md" => "readme",
                              "DATA/LEVEL1.DAT" => "level")
    WarpEngine::Catalog::ReleaseAsset.create!(release: release, kind: "package", path: package)
    if win32
      windows = File.join(container, "#{name}-#{version}-win-x86.zip")
      zip(windows, "WEDOSW", "WEDOSW.EXE" => "PE#{version}", "WEDOS.CFG" => "PATH=/APPS\r\n")
      WarpEngine::Catalog::ReleaseAsset.create!(release: release, kind: "win_x86", path: windows)
    end
    metadata = { name: name, title: name.upcase, version: version }
    metadata[:dos] = dos if dos
    File.write(File.join(container, "#{name}-#{version}.metadata.json"), metadata.to_json)
    software
  end

  def sync = described_class.new(directory).sync!

  def read(*path) = File.binread(File.join(directory_path, *path))

  it "puts a folder of each kind on the directory, without the settings, with an INFO.INI and a FILES.LST" do
    publish("0.6.0")
    publish("0.6.1")

    sync

    expect(Dir.children(directory_path)).to contain_exactly("INDEX.TXT", "WEDOS", "WEDOSW")
    expect(Dir.glob("**/*", base: File.join(directory_path, "WEDOS")).sort)
      .to eq(%w[DATA DATA/LEVEL1.DAT FILES.LST INFO.INI README.md WEDOS.EXE])
    expect(read("WEDOS", "WEDOS.EXE")).to eq("MZ0.6.1")
    expect(read("WEDOS", "INFO.INI"))
      .to eq("[program]\r\nname=WEDOS Store\r\ndescription=Installs DOS programs.\r\nversion=0.6.1\r\nplatform=DOS\r\n" \
             "year=#{Time.current.year}\r\n")
    expect(read("WEDOSW", "INFO.INI")).to include("name=WEDOS for Windows\r\n", "platform=WIN32\r\n")
    expect(read("WEDOSW", "INFO.INI")).not_to include("WEDOS Store")
  end

  it "gives INFO.INI the label of the category as the genre and the year of the release" do
    WarpEngine::Catalog::SoftwareCategory.create!(key: "tool", label: "Tool")
    publish("0.6.1").update!(category: "tool")
    WarpEngine::Catalog::Release.find_by(version: "0.6.1").update!(created_at: Time.zone.local(2025, 10, 25))

    sync

    expect(read("WEDOS", "INFO.INI")).to end_with("platform=DOS\r\ngenre=Tool\r\nyear=2025\r\n")
  end

  it "lists every file but itself in FILES.LST, as WEDOS checks them" do
    publish("0.6.1")

    sync

    lines = read("WEDOS", "FILES.LST").split("\r\n")
    expect(lines.map { |line| line.split(" ", 3).last }).to eq(%w[DATA/LEVEL1.DAT INFO.INI README.md WEDOS.EXE])
    expect(lines[3]).to eq("#{format('%08x', Zlib.crc32('MZ0.6.1'))} 7 WEDOS.EXE")
  end

  it "keeps a folder it did not write, and removes one that left the catalog" do
    FileUtils.mkdir_p(File.join(directory_path, "HELLO"))
    software = publish("0.6.1")
    sync

    software.soft_delete!
    result = sync

    expect(result.removed).to contain_exactly("WEDOS", "WEDOSW")
    expect(Dir.children(directory_path)).to contain_exactly("INDEX.TXT", "HELLO")
  end

  it "rewrites a folder only for a new release, and replaces it whole" do
    publish("0.6.0")
    sync
    File.write(File.join(directory_path, "WEDOS", "STALE.TXT"), "left over")

    expect(sync).not_to be_changed

    publish("0.6.1")
    result = sync

    expect(result.written.map(&:file)).to contain_exactly("WEDOS", "WEDOSW")
    expect(File.exist?(File.join(directory_path, "WEDOS", "STALE.TXT"))).to be(false)
    expect(Dir.children(directory_path)).not_to include("WEDOS.NEW", "WEDOS.OLD")
  end

  it "leaves a program without a Win32 build with its DOS folder only, and skips one without a dos block" do
    publish("0.6.1", win32: false)
    publish("1.0.0", dos: nil, name: "nometa")

    entries, skipped = described_class.new(directory).plan

    expect(entries.map(&:file)).to eq([ "WEDOS" ])
    expect(skipped.map(&:to_s)).to eq([ "nometa: no package folder in the metadata of 1.0.0; no win_x86 folder in the metadata of 1.0.0" ])
  end

  it "skips a folder name a DOS store cannot hold" do
    publish("0.6.1", dos: dos_block.merge(folder: "WEDOSALLER"), win32: false)

    expect(described_class.new(directory).plan.last.map(&:to_s))
      .to eq([ "we-dos: \"WEDOSALLER\" is not a usable folder name; no win_x86 asset in any release" ])
  end

  it "refuses a zip entry that climbs out of the folder" do
    software = publish("0.6.1", win32: false)
    zip(File.join(container, "we-dos-0.6.1.zip"), "WEDOS", "../EVIL.EXE" => "x")
    software.reload

    expect { sync }.to raise_error(ArgumentError, /unsafe path/)
    expect(File.exist?(File.join(container, "directories", "EVIL.EXE"))).to be(false)
  end
end
