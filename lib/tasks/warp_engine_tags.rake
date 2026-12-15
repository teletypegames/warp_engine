namespace :warp_engine do
  namespace :tags do
    desc "List the named tags, the kept softwares missing a value of one, and the values no longer declared " \
         "(fails when a value is no longer declared)"
    task check: :environment do
      result = WarpEngine::Catalog::TagCheckService.new.check
      puts "#{result.tags.size} named tags: #{result.tags.map { |tag| "#{tag.key} (#{tag.value_keys.join(', ')})" }.join('; ')}"
      result.missing.each { |name, keys| puts "missing  #{name}: #{keys.join(', ')}" }
      result.orphans.each { |tagging| puts "orphan   #{tagging.software&.name}: #{tagging.tag_key}=#{tagging.value_key}" }
      WarpEngine::Tasks.fail!("#{result.orphans.size} value(s) no longer declared") unless result.ok?
    end
  end
end
