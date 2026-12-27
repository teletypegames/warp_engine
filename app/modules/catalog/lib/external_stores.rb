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
    #     external_stores "https://itch.io", "https://plus4world.com" => "Plus4World"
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

      # Returns the name of the store at +base_url+: the one the host gave it
      # (WarpEngine::Configuration#external_store_names), else its host name.
      def name_of(base_url) = WarpEngine.config.external_store_names[base_url] || host_of(base_url)

      # Returns the label a link to +url+ has unless it is given one: the name
      # of the store it is a page of, else the host name of +url+, or +nil+
      # when +url+ is no web address.
      def label_for(url)
        base_url = base_url_of(url)
        base_url ? name_of(base_url) : host_of(url)
      end

      # Returns the host name in +url+ without +www.+, or +nil+ when it is no
      # web address.
      def host_of(url) = ADDRESS.match(url.to_s)&.[](:host)&.downcase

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
