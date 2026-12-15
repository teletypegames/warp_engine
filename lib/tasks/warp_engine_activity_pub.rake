namespace :warp_engine do
  namespace :activity_pub do
    desc "Give every eligible software a fediverse actor and write the posts of its releases without sending them " \
         "(WarpEngine::Feeds::ActivityPub::CatalogService#backfill); DRY_RUN=1 only lists"
    task backfill: :environment do
      WarpEngine::Tasks.fail!("ActivityPub is off (activity_pub enabled, base_url or site_url)") unless WarpEngine::Feeds::ActivityPub.enabled?

      dry_run = WarpEngine::Tasks.dry_run?
      result = WarpEngine::Feeds::ActivityPub::CatalogService.new.backfill(dry_run: dry_run)
      result.actors.each { |name| puts "  actor #{name}" }
      result.notes.each { |line| puts "  post #{line}" }
      puts "#{result.actors.size} actor(s), #{result.notes.size} post(s)#{' (dry run)' if dry_run}"
    end

    desc "Follow another engine's catalog actor: rake warp_engine:activity_pub:follow[catalog@games.example]"
    task :follow, %i[target] => :environment do |_task, args|
      WarpEngine::Tasks.fail!("ActivityPub is off") unless WarpEngine::Feeds::ActivityPub.enabled?

      follow = WarpEngine::Feeds::ActivityPub::RemoteService.new.follow(args[:target].to_s)
      puts "following #{follow.actor_uri} (#{follow.status})"
    end

    desc "Delete the ActivityPub delivery log lines older than delivery_retention_days"
    task prune: :environment do
      puts "#{WarpEngine::Feeds::ActivityPub::CatalogService.new.prune_deliveries} old deliveries deleted"
    end
  end
end
