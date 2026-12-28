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
      # [rule]      only the softwares this WarpEngine::Catalog::TagRule lets through, or +nil+
      # [sort]      a key of SORTS
      # [channel]   +beta+ makes a newer pre-release the latest; +stable+ (default) otherwise
      # [product]   only the variants of this product (WarpEngine::Catalog::Software#product_key)
      #
      # Every software carries its +product+ (WarpEngine::Catalog::ProductService):
      # the other variants the caller may see, read in one query.
      def index(owner_id: nil, subject: nil, page: nil, per_page: nil, statuses: [], platform: nil, category: nil, tags: {}, query: nil,
                rule: nil, sort: nil, channel: ReleaseChannel::STABLE, product: nil)
        visible = visible_scope(subject)
        scope = filtered(visible, owner_id: owner_id, statuses: statuses, platform: platform, category: category, tags: tags,
                                  query: query, rule: rule, product: product)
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
        Current.products = ProductService.new(scope: rule ? rule.apply(visible) : visible).for_softwares(softwares)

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
      # matching every filter, and +statuses+, +platforms+, +categories+
      # (empty when the catalog has no such tag; the softwares without a
      # value counted under the empty key) and +tags+ (the host's own
      # tags: tag key to a Hash of value key to count), each counted with
      # every filter but its own. Takes the filters of #index.
      def facets(owner_id: nil, subject: nil, statuses: [], platform: nil, category: nil, tags: {}, query: nil, rule: nil, product: nil)
        base = filtered(visible_scope(subject), owner_id: owner_id, query: query, rule: rule, product: product)
        {
          api:        API_VERSION,
          total:      filtered(base, statuses: statuses, platform: platform, category: category, tags: tags).count,
          statuses:   builtin_counts(Tags::STATUS, filtered(base, platform: platform, category: category, tags: tags)),
          platforms:  filtered(base, statuses: statuses, category: category, tags: tags).group(:platform).count,
          categories: builtin_counts(Tags::CATEGORY, filtered(base, statuses: statuses, platform: platform, tags: tags)),
          tags:       tag_facets(base, statuses: statuses, platform: platform, category: category, tags: tags)
        }
      end

      # Returns the vocabulary of the catalog as a Hash: +api+, the
      # +statuses+ (the values of the builtin +status+ tag: +key+, +label+,
      # +badgeLabel+, +abbr+, +position+, +badge+ and +defaultVisible+, whether
      # the +clients+ audience lets the status through), the +categories+ (the
      # values of the builtin +category+ tag: +key+, +label+, +badgeLabel+,
      # +abbr+, +position+ and the +count+ of softwares visible to +subject+),
      # both empty when the catalog has no such tag; the host's own named
      # +tags+ (+key+, +label+, +description+, +position+ among them and their +values+:
      # +key+, +label+, +badgeLabel+, +abbr+, +badge+, +position+, +count+);
      # and the +audiences+ a client may ask the catalog to apply (+clients+:
      # its +allow+ and +deny+ lists, WarpEngine::Catalog::TagRule).
      #
      # The texts are in +language+ (a code of WarpEngine::Languages.available;
      # the default language without one), named in +lang+.
      def vocabulary(subject: nil, language: nil)
        language = Languages.resolve(language)
        visible = visible_scope(subject)
        clients = Audiences.rule(Audiences::CLIENTS)
        {
          api: API_VERSION,
          lang: language,
          statuses: builtin_values(Tags::STATUS, visible, language) do |value, _count|
            { badge: value.badge, defaultVisible: clients.admits_value?(Tags::STATUS, value.key) }
          end,
          categories: builtin_values(Tags::CATEGORY, visible, language) { |_value, count| { count: count } },
          tags: tag_vocabulary(visible, language),
          audiences: { Audiences::CLIENTS => clients.to_h }
        }
      end

      private

      def filtered(scope, owner_id: nil, statuses: [], platform: nil, category: nil, tags: {}, query: nil, rule: nil, product: nil)
        scope = scope.with_owner(owner_id).with_statuses(statuses).with_platform(platform).with_category(category).with_tags(tags)
                     .with_product(product).search(query)
        rule ? rule.apply(scope) : scope
      end

      def builtin_counts(key, scope)
        return {} unless Tags.find(key)

        SoftwareTaggingRepository.value_counts(key, scope)
      end

      def builtin_values(key, visible, language)
        tag = Tags.find(key)
        return [] unless tag

        counts = SoftwareTaggingRepository.value_counts(key, visible)
        tag.values.map do |value|
          { key: value.key, label: value.label(language), badgeLabel: value.badge_label(language), abbr: value.abbr, position: value.position }
            .merge(yield(value, counts.fetch(value.key, 0)))
        end
      end

      def tag_facets(base, statuses:, platform:, category:, tags:)
        Tags.own.map(&:key).index_with do |key|
          others = filtered(base, statuses: statuses, platform: platform, category: category, tags: tags.except(key))
          SoftwareTaggingRepository.value_counts(key, others)
        end
      end

      def tag_vocabulary(visible, language)
        Tags.own.each_with_index.map do |tag, index|
          counts = SoftwareTaggingRepository.value_counts(tag.key, visible)
          { key: tag.key, label: tag.label(language), description: tag.description(language), position: index + 1,
            values: tag.values.map do |value|
              { key: value.key, label: value.label(language), badgeLabel: value.badge_label(language), abbr: value.abbr, badge: value.badge,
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
