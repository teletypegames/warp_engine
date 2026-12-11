ActiveAdmin.register_page "Tags" do
  menu parent: "WarpEngine", priority: 5, label: "Tags", if: proc { WarpEngine::Catalog::Tags.any? }

  content do
    para "The named tags are declared in the host's configuration (tag ... do value ... end); a software carries at most one value of a tag.",
         class: "we-muted"

    WarpEngine::Catalog::SoftwareService.new.vocabulary[:tags].each do |tag|
      panel "#{tag[:label]} (#{tag[:key]})" do
        para tag[:description] if tag[:description].present?
        table_for tag[:values] do
          column("Key") { |value| value[:key] }
          column("Label") { |value| value[:label] }
          column("Badge") { |value| value[:badgeLabel] }
          column("Abbr") { |value| value[:abbr] }
          column("Softwares") do |value|
            link_to value[:count], admin_softwares_path(q: { taggings_value_key_eq: value[:key] })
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
