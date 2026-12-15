namespace :warp_engine do
  namespace :layers do
    desc "Checks that the engine keeps to its modules and layers (RULE=queries|layers|modules narrows it)"
    task :check do
      require "warp_engine"
      problems = WarpEngine::LayerCheck.new.problems
      problems = problems.select { |problem| problem.rule.to_s == ENV["RULE"] } if ENV["RULE"]
      problems.each { |problem| puts problem }
      WarpEngine::Tasks.fail!("#{problems.size} problems") if problems.any?
      puts "The modules keep to their layers."
    end
  end
end
