module WarpEngine
  module Catalog
    # The catalog read API: the paged software list, its facet counts and the
    # status and category vocabulary, all limited to what the access policy shows
    # the subject.
    class SoftwareService
      include SoftwareResponseBuilder

      # The orders #index accepts by name: +title+ (default), +updated+ and +newest+.
      SORTS = {
        "title"   => [ Arel.sql("LOWER(softwares.title) ASC"), Arel.sql("softwares.id ASC") ],
        "updated" => [ Arel.sql("softwares.updated_at DESC"), Arel.sql("softwares.id DESC") ],
        "newest"  => [ Arel.sql("softwares.created_at DESC"), Arel.sql("softwares.id DESC") ]
      }.freeze

      # Returns a page of the catalog as a Hash: +api+ (WarpEngine::API_VERSION),
      # +page+, +perPage+, +total+, +totalPages+, +nextPage+ (+nil+ on the last
      # page) and +softwares+, the catalog entries.
      #
      # [owner_id]  only the softwares of this owner
      # [subject]   the caller, or +nil+ when anonymous
      # [page]      the page number (from 1); without it and +per_page+ every software is on one page
      # [per_page]  the page size, clamped to <tt>WarpEngine.config.catalog_max_page_size</tt>;
      #             defaults to <tt>catalog_page_size</tt> when +page+ is given
      # [statuses]  only these statuses
      # [platform]  only this platform
      # [category]  only this category
      # [tags]      only these named tag values: tag key => value keys (see WarpEngine::Catalog::Tags.filter)
      # [query]     a search text
      # [sort]      a key of SORTS
      # [channel]   +beta+ makes a newer pre-release the latest; +stable+ (default) otherwise
      def index(owner_id: nil, subject: nil, page: nil, per_page: nil, statuses: [], platform: nil, category: nil, tags: {}, query: nil,
                sort: nil, channel: ReleaseChannel::STABLE)
        scope = filtered(visible_scope(subject), owner_id: owner_id, statuses: statuses, platform: platform, category: category, tags: tags,
                                                 query: query)
        total = scope.count
        per = page_size(per_page, total, paged: !page.nil?)
        current = [ page.to_i, 1 ].max
        pages = per.zero? ? 1 : [ (total.to_f / per).ceil, 1 ].max

        softwares = scope.includes(releases: [ :release_assets ])
                         .includes(:links, :source, :software_images, :taggings)
                         .order(*SORTS.fetch(sort.to_s, SORTS["title"]))
                         .offset((current - 1) * per)
                         .limit(per)
                         .to_a
        counts = download_counts_for(softwares.flat_map { |sw| sw.releases.map(&:id) })

        {
          api:        API_VERSION,
          page:       current,
          perPage:    per,
          total:      total,
          totalPages: pages,
          nextPage:   current < pages ? current + 1 : nil,
          softwares:  softwares.map { |sw| build_response(sw, sw.releases.to_a, counts, subject: subject, channel: channel) }
        }
      end

      # Returns the facet counts of the catalog as a Hash: +api+, the +total+
      # matching every filter, and +statuses+, +platforms+, +categories+ and
      # +tags+ (tag key to a Hash of value key to count), each counted with
      # every filter but its own. Takes the filters of #index.
      def facets(owner_id: nil, subject: nil, statuses: [], platform: nil, category: nil, tags: {}, query: nil)
        base = filtered(visible_scope(subject), owner_id: owner_id, query: query)
        {
          api:        API_VERSION,
          total:      filtered(base, statuses: statuses, platform: platform, category: category, tags: tags).count,
          statuses:   filtered(base, platform: platform, category: category, tags: tags).group(:status).count.transform_keys(&:to_s),
          platforms:  filtered(base, statuses: statuses, category: category, tags: tags).group(:platform).count,
          categories: filtered(base, statuses: statuses, platform: platform, tags: tags).group(:category).count.transform_keys(&:to_s),
          tags:       tag_facets(base, statuses: statuses, platform: platform, category: category, tags: tags)
        }
      end

      # Returns the vocabulary of the catalog as a Hash: +api+, the +statuses+
      # (+key+, +label+, +position+, +defaultVisible+, +badge+), the
      # +categories+ (+key+, +label+, +position+ and the +count+ of softwares
      # visible to +subject+) and the named +tags+ (+key+, +label+,
      # +description+, +position+ and their +values+: +key+, +label+,
      # +badgeLabel+, +abbr+, +badge+, +position+, +count+).
      def vocabulary(subject: nil)
        visible = visible_scope(subject)
        counts = visible.group(:category).count
        {
          api: API_VERSION,
          statuses: SoftwareStatusRepository.ensured.map do |status|
            { key: status.key, label: status.label, position: status.position,
              defaultVisible: status.default_visible, badge: status.badge }
          end,
          categories: SoftwareCategoryRepository.ordered.map do |category|
            { key: category.key, label: category.label, position: category.position,
              count: counts.fetch(category.key, 0) }
          end,
          tags: tag_vocabulary(visible)
        }
      end

      private

      def filtered(scope, owner_id: nil, statuses: [], platform: nil, category: nil, tags: {}, query: nil)
        scope.with_owner(owner_id).with_statuses(statuses).with_platform(platform).with_category(category).with_tags(tags).search(query)
      end

      def tag_facets(base, statuses:, platform:, category:, tags:)
        Tags.keys.index_with do |key|
          others = filtered(base, statuses: statuses, platform: platform, category: category, tags: tags.except(key))
          SoftwareTaggingRepository.value_counts(key, others)
        end
      end

      def tag_vocabulary(visible)
        Tags.all.map do |tag|
          counts = SoftwareTaggingRepository.value_counts(tag.key, visible)
          { key: tag.key, label: tag.label, description: tag.description, position: tag.position,
            values: tag.values.map do |value|
              { key: value.key, label: value.label, badgeLabel: value.badge_label, abbr: value.abbr, badge: value.badge,
                position: value.position, count: counts.fetch(value.key, 0) }
            end }
        end
      end

      def page_size(per_page, total, paged:)
        return [ total, 1 ].max unless paged || per_page.present?

        requested = per_page.present? ? per_page.to_i : WarpEngine.config.catalog_page_size.to_i
        requested.clamp(1, WarpEngine.config.catalog_max_page_size.to_i)
      end
    end
  end
end
