namespace :warp_engine do
  namespace :sync do
    find_peer = lambda do |key|
      WarpEngine::Feeds::Sync::PeerRepository.find_kept_by_label_or_id(key.to_s) || WarpEngine::Tasks.fail!("No sync peer #{key.inspect}")
    end

    desc "Push releases to a sync peer (by label or id; ALL_PEERS=1 for every outbound one): the newest allowed " \
         "release of every software, ALL=1 every allowed release (a full sync). FILTERED=0 leaves the configured " \
         "filters out; CHANNELS, SOFTWARES (or the second argument), PLATFORMS, CATEGORIES and STATUSES narrow it " \
         "(comma separated); FORCE=1 sends again what the peer has; DRY_RUN=1 only lists"
    task :push, %i[peer software] => :environment do |_task, args|
      peers = WarpEngine::Tasks.flag?("ALL_PEERS") ? WarpEngine::Feeds::Sync::PeerRepository.outbound_by_label.to_a : [ find_peer.call(args[:peer]) ]
      WarpEngine::Tasks.fail!("No outbound sync peer") if peers.empty?

      criteria = WarpEngine::Feeds::Sync::Criteria.build(
        mode: WarpEngine::Tasks.flag?("ALL") ? "all" : "latest", filtered: ENV["FILTERED"] != "0", channels: ENV["CHANNELS"],
        softwares: args[:software].presence || ENV["SOFTWARES"], platforms: ENV["PLATFORMS"],
        categories: ENV["CATEGORIES"], statuses: ENV["STATUSES"], skip_existing: !WarpEngine::Tasks.flag?("FORCE")
      )
      puts "#{peers.map(&:label).join(', ')}: #{criteria.summary}"
      service = WarpEngine::Feeds::Sync::SyncService.new
      if WarpEngine::Tasks.dry_run?
        plan = service.plan(criteria)
        plan.releases.each { |release| puts "  would push #{release.software.name} #{release.version}" }
        plan.skipped.each { |line| puts "  skipped #{line}" }
        puts "#{plan.releases.size} release(s) to #{peers.size} peer(s) (dry run)"
      else
        result = service.run(criteria, peers: peers)
        result.skipped.each { |line| puts "  skipped #{line}" }
        puts "#{result.queued} push(es) queued"
      end
    rescue WarpEngine::Feeds::Sync::SyncService::DisabledError, ArgumentError => e
      WarpEngine::Tasks.fail!(e.message)
    end

    desc "Ask a sync peer's transport (by label or id) whether the other side takes us"
    task :check, %i[peer] => :environment do |_task, args|
      peer = find_peer.call(args[:peer])
      result = WarpEngine::Feeds::Sync::SyncService.new.check(peer)
      line = "#{peer.label}: #{result.message}#{" (WarpEngine #{result.version})" if result.version}"
      result.ok ? puts(line) : WarpEngine::Tasks.fail!(line)
    end

    desc "Issue a new inbound token for a sync peer (by label or id) into the file FILE (mode 600), never to the screen"
    task :inbound_token, %i[peer] => :environment do |_task, args|
      peer = find_peer.call(args[:peer])
      file = WarpEngine::Tasks.env!("FILE", "where the token goes")
      WarpEngine::Tasks.write_private(file, "")
      token = peer.issue_inbound_token!
      WarpEngine::Tasks.write_private(file, token.plain_token)
      puts "#{peer.label}: inbound token #{token.token_prefix}… written to #{file}"
    end

    desc "Delete the sync events older than event_retention_days"
    task prune: :environment do
      puts "#{WarpEngine::Feeds::Sync::SyncService.new.prune_events} sync event(s) deleted"
    end
  end
end
