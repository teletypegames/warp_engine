namespace :warp_engine do
  namespace :runtimes do
    report = lambda do |title, result|
      puts "#{title}#{' (dry run)' if WarpEngine::Tasks.dry_run?}: #{result.count}"
      result.lines.each { |line| puts "  #{line}" }
    end

    desc "List the runtimes, their installed versions and the platforms bound to them"
    task list: :environment do
      WarpEngine::Platform::RuntimeMaintenanceService.new.listing.each { |line| puts line }
    end

    desc "Install the downloaded runtimes and the components the platforms need " \
         "(NAME=, VERSION=, COMPONENTS=core:vice_x64,core:puae; DRY_RUN=1 only lists)"
    task install: :environment do
      service = WarpEngine::Platform::RuntimeInstallService.new
      results = service.install_all(names: ENV["NAME"].presence && [ ENV["NAME"] ], version: ENV["VERSION"].presence,
                                    components: WarpEngine::Platform::RuntimeInstallService.parse_components(ENV["COMPONENTS"]),
                                    dry_run: WarpEngine::Tasks.dry_run?)
      results.each do |result|
        puts "#{result.name} #{result.version}#{' (dry run)' if result.dry_run}: #{result.fetched.size} to fetch, #{result.kept.size} in place"
        result.fetched.each { |file| puts "  + #{file}" }
      end
    rescue WarpEngine::Platform::RuntimeInstallService::Error, ArgumentError => e
      WarpEngine::Tasks.fail!(e.message)
    end

    desc "Check every installed runtime file against its recorded SHA-256 (fails when one differs)"
    task verify: :environment do
      broken = WarpEngine::Platform::RuntimeInstallService.new.verify_all
      broken.each { |file| puts "damaged or missing: #{file}" }
      WarpEngine::Tasks.fail!("#{broken.size} runtime file(s) damaged or missing.") if broken.any?
      puts "Every runtime file is intact."
    end

    desc "Move the releases of a runtime version to another (NAME=, FROM=, TO=; DRY_RUN=1 only lists)"
    task rebind: :environment do
      result = WarpEngine::Platform::RuntimeMaintenanceService.new.rebind(
        name: WarpEngine::Tasks.env!("NAME", "the runtime"), from: WarpEngine::Tasks.env!("FROM", "the version the releases leave"),
        to: WarpEngine::Tasks.env!("TO", "the version they move to"), dry_run: WarpEngine::Tasks.dry_run?
      )
      report.call("Releases moved", result)
    end

    desc "Bind the releases that play from an html folder to the runtime version the folder holds; UNPLAYED=1 " \
         "binds the ones without an html folder to the current version (PLATFORMS=c64,plus4; EXCLUDE=we-dos; DRY_RUN=1 only lists)"
    task migrate: :environment do
      result = WarpEngine::Platform::RuntimeMaintenanceService.new.migrate(
        dry_run: WarpEngine::Tasks.dry_run?, platforms: WarpEngine::Tasks.list("PLATFORMS"),
        unplayed: WarpEngine::Tasks.flag?("UNPLAYED"), exclude: WarpEngine::Tasks.list("EXCLUDE") || []
      )
      report.call("Releases bound", result)
    end

    desc "Remove the html folders of the releases that play in a runtime (PLATFORMS=; DRY_RUN=1 only lists)"
    task prune_html: :environment do
      result = WarpEngine::Platform::RuntimeMaintenanceService.new.prune_html(dry_run: WarpEngine::Tasks.dry_run?,
                                                                         platforms: WarpEngine::Tasks.list("PLATFORMS"))
      report.call("html folders removed", result)
    end

    desc "Remove the runtime versions no release uses and that are not current (DRY_RUN=1 only lists)"
    task gc: :environment do
      result = WarpEngine::Platform::RuntimeMaintenanceService.new.gc(dry_run: WarpEngine::Tasks.dry_run?)
      report.call("Runtime versions removed", result)
    end
  end
end
