namespace :warp_engine do
  namespace :local do
    quiet = -> { ActiveRecord::Base.logger = nil }

    run_task = lambda do |kind, target|
      quiet.call
      task = WarpEngine::Local::ProviderService.new.run_now(kind, target) { |text| puts "  #{text}" }
      WarpEngine::Tasks.fail!("#{target}: #{task.error}") if task.state == "failed"
    rescue WarpEngine::Local::Error, ArgumentError => e
      WarpEngine::Tasks.fail!(e.message)
    end

    desc "List the local providers (git server, CI) and their state"
    task status: :environment do
      quiet.call
      WarpEngine::Local::ProviderService.new.list.each do |line|
        puts format("%-12s %-8s %-12s %s", line.key, line.role, line.state, line.message)
      end
    end

    desc "Start a local provider and what it needs (gitea, woodpecker), and set it up; waits and prints the steps"
    task :enable, %i[key] => :environment do |_task, args|
      run_task.call("enable", args[:key].to_s)
    end

    desc "Stop a local provider and what needs it; the data stays"
    task :disable, %i[key] => :environment do |_task, args|
      run_task.call("disable", args[:key].to_s)
    end

    desc "Remove a local provider's containers (and what needs it); PURGE=1 removes its data and sign-ins too"
    task :remove, %i[key] => :environment do |_task, args|
      run_task.call(WarpEngine::Tasks.flag?("PURGE") ? "purge" : "remove", args[:key].to_s)
    end

    desc "Print a local provider's generated sign-in as KEY=value lines (URL, USER, PASSWORD)"
    task :credentials, %i[key] => :environment do |_task, args|
      quiet.call
      record = WarpEngine::Local::ProviderStateRepository.find_by_key(args[:key])
      WarpEngine::Tasks.fail!("#{args[:key]} was never started") if record.nil?

      record.provider.credentials.each { |key, value| puts "#{key.to_s.upcase}=#{value}" }
    end
  end
end
