module WarpEngine
  module Catalog
    # Controller concern that reads the catalog filters <tt>GET /api/software</tt>
    # and <tt>GET /api/software/facets</tt> share from the request parameters:
    # +owner_id+, +status+ and +category+ (comma-separated), +platform+,
    # <tt>tag[KEY]</tt>, +q+, +product+ (the variants of one product), and the tag rule: +allow+ and +deny+
    # (comma-separated <tt>tag:value</tt> entries, WarpEngine::Catalog::TagRule)
    # or else +audience+ (+clients+ or +public+, the rule in force of
    # WarpEngine::Catalog::Audiences). A store engine passes these without
    # knowing which tags the catalog has; a malformed entry is dropped.
    module CatalogFilters
      extend ActiveSupport::Concern

      private

      def catalog_filters
        {
          owner_id: params[:owner_id],
          statuses: params[:status].to_s.split(",").map(&:strip).reject(&:blank?),
          platform: params[:platform].presence,
          category: params[:category].presence,
          tags:     Tags.filter(params[:tag]),
          query:    params[:q].presence,
          product:  params[:product].presence&.to_s,
          rule:     requested_rule
        }
      end

      def requested_rule
        allow = rule_entries(params[:allow])
        deny = rule_entries(params[:deny])
        return TagRule.build(allow: allow, deny: deny) if allow.any? || deny.any?

        audience = params[:audience].to_s
        Audiences::KEYS.include?(audience) ? Audiences.rule(audience) : nil
      end

      def rule_entries(value)
        value.to_s.split(",").filter_map do |entry|
          TagRule.entries([ entry ]).first
        rescue ArgumentError
          nil
        end
      end
    end
  end
end
