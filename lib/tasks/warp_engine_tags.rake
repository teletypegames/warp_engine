namespace :warp_engine do
  namespace :tags do
    desc "List the named tags, the kept softwares missing a value of one, and the values no longer declared " \
         "(exits 1 when a value is no longer declared)"
    task check: :environment do
      tags = WarpEngine::Catalog::Tags.all
      puts "#{tags.size} named tags: #{tags.map { |tag| "#{tag.key} (#{tag.value_keys.join(', ')})" }.join('; ')}"
      WarpEngine::Catalog::SoftwareRepository.by_title.includes(:taggings).each do |software|
        missing = tags.map(&:key) - software.tags.keys
        puts "missing  #{software.name}: #{missing.join(', ')}" if missing.any?
      end
      orphans = WarpEngine::Catalog::SoftwareTaggingRepository.orphans
      orphans.each { |tagging| puts "orphan   #{tagging.software&.name}: #{tagging.tag_key}=#{tagging.value_key}" }
      exit 1 if orphans.any?
    end
  end
end
