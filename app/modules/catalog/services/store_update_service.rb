module WarpEngine
  module Catalog
    # The store links of the softwares (a WarpEngine::Catalog::SoftwareLink
    # under one of WarpEngine::Catalog::ExternalStores): which wait for the latest stable release, and ticking one
    # off once it is in the store. A tick names the release
    # it was made for, so a release that came out meanwhile leaves the link
    # waiting.
    #
    #   service = StoreUpdateService.new
    #   service.rows(base_url: "https://csdb.dk")        # what still waits
    #   service.carry!(link_id: 7, release_id: 42)       # carried to the store
    class StoreUpdateService
      # The release is not the latest stable release of the link's software.
      class NotLatest < StandardError
      end

      # One store link: the +link+, the +latest+ stable release of
      # its software (or +nil+), the +carried+ release (or +nil+), and whether
      # it is +updated+ (the carried release is the latest).
      class Row < ::Data.define(:link, :latest, :carried, :updated)
        # Whether the link waits for the latest release.
        def due? = !updated && !latest.nil?
      end

      # [repository] the WarpEngine::Catalog::SoftwareLinkRepository to read
      #              and write through (default: the class's own)
      def initialize(repository: SoftwareLinkRepository.new)
        @repository = repository
      end

      # Returns the Row of every store link of a software with a stable
      # release, only those still due unless +all+, only those to the store at
      # +base_url+ when given.
      def rows(base_url: nil, all: false)
        rows = @repository.stores(base_url: base_url).map { |link| row(link) }.reject { |row| row.latest.nil? }
        all ? rows : rows.select(&:due?)
      end

      # Returns the base URLs of the stores the host lists.
      def store_base_urls = ExternalStores.all

      # Returns the Row of the link +link_id+ (kept). Raises
      # ActiveRecord::RecordNotFound.
      def find(link_id) = row(@repository.find_kept(link_id.to_i))

      # Ticks the link +link_id+ off: the release +release_id+ is carried to
      # its store now. Saves +carried_release+ and +carried_at+ and returns
      # the Row. Raises NotLatest when +release_id+ is not the latest stable
      # release of the link's software (a newer one came out meanwhile),
      # ActiveRecord::RecordNotFound for an unknown link and for one that is
      # no store link.
      def carry!(link_id:, release_id:)
        link = @repository.find_kept(link_id.to_i)
        raise ActiveRecord::RecordNotFound, "link #{link_id} is not to a store" unless link.store?

        latest = link.latest_release
        raise NotLatest, "release #{release_id} is not the latest stable release of #{link.software.name}" unless latest && latest.id == release_id.to_i

        link.update!(carried_release: latest, carried_at: Time.current)
        row(link)
      end

      # Takes the tick back from the link +link_id+: no release is known to
      # be in its store. Returns the Row. Raises ActiveRecord::RecordNotFound.
      def uncarry!(link_id:)
        link = @repository.find_kept(link_id.to_i)
        link.update!(carried_release: nil, carried_at: nil)
        row(link)
      end

      private

      def row(link)
        latest = link.latest_release
        carried = link.carried_release
        Row.new(link: link, latest: latest, carried: carried, updated: !latest.nil? && carried&.id == latest.id)
      end
    end
  end
end
