namespace :warp_engine do
  namespace :releases do
    desc "Remove the development builds superseded on their branch or not updated for TTL_DAYS days " \
         "(default: the configured dev_release_ttl_days; the kept branches stay; DRY_RUN=1 only lists)"
    task prune_dev: :environment do
      dry_run = WarpEngine::Tasks.dry_run?
      ttl_days = WarpEngine::Tasks.integer("TTL_DAYS", WarpEngine.config.dev_release_ttl_days.to_i)
      WarpEngine::Tasks.fail!("TTL_DAYS must be at least 1, not #{ttl_days}") unless ttl_days.positive?

      result = WarpEngine::Publish::DevReleaseService.new.prune(ttl_days: ttl_days, dry_run: dry_run)
      puts "Development builds removed#{' (dry run)' if dry_run}: #{result.count}"
      result.lines.each { |line| puts "  #{line}" }
    end

    desc "Remove the assets of the kinds a software turned off from its releases (NAME= one software; DRY_RUN=1 only lists)"
    task purge_disabled: :environment do
      dry_run = WarpEngine::Tasks.dry_run?
      softwares = if ENV["NAME"].present?
        [ WarpEngine::Catalog::SoftwareRepository.find_kept_by_name(ENV["NAME"]) || WarpEngine::Tasks.fail!("No software #{ENV['NAME'].inspect}") ]
      end
      result = WarpEngine::Catalog::DisabledKindsService.new.purge(softwares: softwares, dry_run: dry_run)
      puts "Assets of disabled kinds removed#{' (dry run)' if dry_run}: #{result.count}"
      result.lines.each { |line| puts "  #{line}" }
    end
  end
end
