ActiveAdmin.register_page "Tags" do
  menu parent: WarpEngine::Admin::Menu.parent(:catalog), label: "Tags", if: proc { WarpEngine::Catalog::Tags.all.any? }

  content do
    para "The named tags are declared in the host's configuration (tag ... do value ... end); a software carries at most one value of a tag. " \
         "status and category are the engine's own; the host may replace or remove them.",
         class: "we-muted"

    softwares = WarpEngine::Catalog::SoftwareRepository.kept
    WarpEngine::Catalog::Tags.all.each do |tag|
      counts = WarpEngine::Catalog::SoftwareTaggingRepository.value_counts(tag.key, softwares)
      flags = [ ("required" if tag.required), ("default: #{tag.default}" if tag.default), ("builtin" if tag.builtin?) ].compact
      panel "#{tag.label} (#{tag.key})#{" — #{flags.join(', ')}" if flags.any?}" do
        para tag.description if tag.description.present?
        table_for tag.values do
          column("Key", &:key)
          column("Label", &:label)
          column("Badge", &:badge_label)
          column("Abbr", &:abbr)
          column("Softwares") do |value|
            link_to counts.fetch(value.key, 0), admin_softwares_path(q: { taggings_value_key_eq: value.key })
          end
        end
      end
    end

    orphans = WarpEngine::Catalog::SoftwareTaggingRepository.orphans
    if orphans.any?
      panel "Values no longer declared" do
        table_for orphans do
          column("Software") { |tagging| tagging.software && link_to(tagging.software.name, admin_software_path(tagging.software)) }
          column("Tag") { |tagging| tagging.tag_key }
          column("Value") { |tagging| tagging.value_key }
        end
      end
    end
  end
end
