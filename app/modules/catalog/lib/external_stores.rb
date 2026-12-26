module WarpEngine
  module Catalog
    # The stores somewhere else a software can also be found in (tic80.com, a
    # partner portal), by their base URL. The host lists them in its
    # configuration (WarpEngine::Configuration#external_stores), and a
    # WarpEngine::Catalog::SoftwareLink whose URL is under one of them is the
    # software's page in that store; nothing marks it on the link. The engine
    # lists none.
    #
    #   WarpEngine.configure do
    #     external_stores "https://tic80.com", "https://itch.io"
    #   end
    #
    #   WarpEngine::Catalog::ExternalStores.base_url_of("https://studio.itch.io/game") # => "https://itch.io"
    module ExternalStores
      # The parts of a web address a link and a store are compared by: the
      # host without +www.+ and the path.
      ADDRESS = %r{\Ahttps?://(?:www\.)?(?<host>[^/\s?#]+)(?<path>[^\s?#]*)}i

      module_function

      # Returns the base URLs of the stores, as the host listed them.
      def all = WarpEngine.config.external_stores

      # Returns the base URL of the store +url+ is a page of, or +nil+. The
      # closest one wins when a store is under another.
      def base_url_of(url) = all.select { |base_url| under?(url, base_url) }.max_by(&:length)

      # Whether +url+ is under +base_url+: on its host or a subdomain of it,
      # within its path. +http+ or +https+ and a +www.+ make no difference.
      def under?(url, base_url)
        page = ADDRESS.match(url.to_s)
        store = ADDRESS.match(base_url.to_s)
        return false if page.nil? || store.nil?

        ".#{page[:host]}".downcase.end_with?(".#{store[:host]}".downcase) && "#{page[:path]}/".start_with?("#{store[:path].to_s.chomp('/')}/")
      end
    end
  end
end
