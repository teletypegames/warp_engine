ActiveAdmin.register_page "Tags" do
  menu parent: WarpEngine::Admin::Menu.parent(:catalog), label: proc { WarpEngine::Admin.t("tags.title") }, if: proc { WarpEngine::Catalog::Tags.all.any? && authorized?(:read, WarpEngine::Catalog::Software) }

  content title: proc { WarpEngine::Admin.t("tags.title") } do
    para WarpEngine::Admin.t("tags.intro"),
         class: "we-muted"

    softwares = WarpEngine::Catalog::SoftwareRepository.kept
    panel WarpEngine::Admin.t("tags.title") do
      table class: "index_table we-tags-table" do
        thead do
          tr do
            %w[tag key label badge abbr softwares].each { |heading| th WarpEngine::Admin.t("tags.head_#{heading}") }
          end
        end
        WarpEngine::Catalog::Tags.all.each do |tag|
          counts = WarpEngine::Catalog::SoftwareTaggingRepository.value_counts(tag.key, softwares)
          flags = [ (WarpEngine::Admin.t("tags.required") if tag.required), (WarpEngine::Admin.t("tags.default", value: tag.default) if tag.default), (WarpEngine::Admin.t("tags.builtin") if tag.builtin?), (WarpEngine::Admin.t("tags.internal") if tag.internal) ].compact
          filter = WarpEngine::Catalog::Tags.scope_name(tag.key)
          rows = tag.values.presence || [ nil ]
          tbody class: "we-tag-group" do
            rows.each_with_index do |value, index|
              tr do
                if index.zero?
                  td rowspan: rows.size, class: "we-tag-cell" do
                    strong tag.label(I18n.locale)
                    div tag.key, class: "we-tag-key"
                    div flags.join(", "), class: "we-tag-flags" if flags.any?
                    div tag.description(I18n.locale), class: "we-tag-description" if tag.description.present?
                  end
                end
                if value
                  td value.key, class: "we-tag-key"
                  td value.label(I18n.locale)
                  td value.badge_label(I18n.locale)
                  td value.abbr
                  td { link_to counts.fetch(value.key, 0), admin_softwares_path(q: { filter => value.key }) }
                else
                  td WarpEngine::Admin.t("tags.no_values"), colspan: 5, class: "we-muted"
                end
              end
            end
          end
        end
      end
    end

    orphans = WarpEngine::Catalog::SoftwareTaggingRepository.orphans
    if orphans.any?
      panel WarpEngine::Admin.t("tags.undeclared") do
        table_for orphans do
          column(WarpEngine::Admin.t("common.software")) { |tagging| tagging.software && link_to(tagging.software.name, admin_software_path(tagging.software)) }
          column(WarpEngine::Admin.t("common.tag")) { |tagging| tagging.tag_key }
          column(WarpEngine::Admin.t("common.value")) { |tagging| tagging.value_key }
        end
      end
    end
  end
end
