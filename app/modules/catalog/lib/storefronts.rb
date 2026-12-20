module WarpEngine
  module Catalog
    # The storefronts of the catalog: the stores somewhere else a software can
    # also be found in (tic80.com, a partner portal). The host declares them in
    # its configuration (WarpEngine::Configuration#storefront); a
    # WarpEngine::Catalog::SoftwareLink of the kind +store+ names one, so a
    # client can show the store links apart, each in its store's style. The
    # engine declares none.
    #
    #   WarpEngine.configure do
    #     storefront :tic80, label: "TIC-80.com", url: "https://tic80.com"
    #   end
    #
    #   WarpEngine::Catalog::Storefronts.find(:tic80).label # => "TIC-80.com"
    module Storefronts
      # One storefront: its +key+ (Tags::KEY_FORMAT), +label+, the store's
      # home +url+ (or +nil+) and its +position+ in the declaration.
      class Storefront < ::Data.define(:key, :label, :url, :position)
        # Returns the storefront as the catalog API answers it.
        def to_payload = { key: key, label: label, url: url, position: position }
      end

      module_function

      # Returns every Storefront in declaration order.
      def all = WarpEngine.config.storefronts.values

      # Returns the storefront keys in order.
      def keys = WarpEngine.config.storefronts.keys

      # Returns the Storefront with the key +key+, or +nil+.
      def find(key) = WarpEngine.config.storefronts[key.to_s]

      # Whether +key+ is a declared storefront.
      def exists?(key) = !find(key).nil?
    end
  end
end
