module WarpEngine
  module Catalog
    # The products of the catalog: the variants of one program on several
    # platforms. A software names the main variant in its +product+
    # (WarpEngine::Catalog::Software#product_key); the variants of a product
    # are its main variant and the softwares of the same owner that name it.
    # A software without +product+ is a product of its own.
    #
    #   ProductService.new(scope: visible).for_softwares(page)
    #   # => { 12 => { key: "impostor", title: "Definitely not an Impostor", softwares: [...] } }
    class ProductService
      # [scope] the softwares the caller may see (a
      #         WarpEngine::Catalog::Software relation, the access policy and
      #         the tag rule applied): only these are listed as variants
      def initialize(scope:)
        @scope = scope
      end

      # Returns the products of +softwares+ in one query, as a Hash of
      # software id to the product payload (#payload); a software whose
      # product has fewer than two visible variants, or whose main variant
      # is not visible, is left out.
      def for_softwares(softwares)
        return {} if softwares.empty?

        groups = SoftwareRepository.new(@scope).variants_of(softwares.map(&:product_key).uniq).to_a.group_by(&:product_key)
        products = {} #: Hash[Integer, Hash[Symbol, untyped]]
        softwares.each_with_object(products) do |software, out|
          product = payload(software, groups.fetch(software.product_key, []))
          out[software.id] = product if product
        end
      end

      # Returns the product +software+ is a variant of, given every visible
      # variant of its key (+group+): +key+, +title+ (the main variant's) and
      # +softwares+ (+name+, +title+, +platform+ and +latestVersion+ of each,
      # the main variant first, then by platform and name); +nil+ without
      # the main variant, with another owner, or with fewer than two.
      def payload(software, group)
        main = group.find { |variant| variant.name == software.product_key }
        return nil if main.nil?

        variants = group.select { |variant| variant.owner_type == main.owner_type && variant.owner_id == main.owner_id }
        return nil if variants.size < 2 || variants.none? { |variant| variant.id == software.id }

        ordered = variants.sort_by { |variant| [ variant.id == main.id ? 0 : 1, variant.platform.to_s, variant.name.to_s ] }
        { key: main.name.to_s, title: main.title.to_s, softwares: ordered.map { |variant| entry(variant) } }
      end

      private

      def entry(variant)
        { name: variant.name.to_s, title: variant.title.to_s, platform: variant.platform.to_s,
          latestVersion: ReleaseChannel.latest(variant.releases.to_a)&.version }
      end
    end
  end
end
