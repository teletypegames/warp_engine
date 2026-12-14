module WarpEngine
  module Feeds
    # What the admin does with a publishing feed (WarpEngine::Feeds::Publishing):
    # hold an event of a manual feed as a +pending+ line of the delivery log,
    # list every title the feed lets through with its state, send titles by
    # hand, send or drop a pending line, and set the publish mode.
    class PublishingService
      # Raised for a feed that is not a publishing feed.
      class NotPublishing < Error; end

      # The states of a title on a publishing feed.
      STATES = %w[published outdated not_published pending refused].freeze

      # One title of #status: the +software+, the +release+ a publish would
      # send (or +nil+), what is up (+publication+, a WarpEngine::Feeds::FeedPublication
      # or +nil+), the newest +pending+ line (or +nil+), its +state+ (one of
      # STATES) and the +reason+ it cannot go out (or +nil+).
      Row = ::Data.define(:software, :release, :publication, :pending, :state, :reason) do
        # Returns the row as the Admin API answers it.
        def to_payload
          { softwareId: software.id, name: software.name, title: software.title, version: release&.version,
            publishedVersion: publication&.version, remoteUrl: publication&.remote_url, remoteStatus: publication&.remote_status,
            publishedAt: publication&.published_at&.iso8601(3), pendingId: pending&.id, pendingEvent: pending&.event,
            state: state, reason: reason }
        end
      end

      # What #publish answers per name: the +name+, whether it was +queued+
      # and the +reason+ when not.
      Outcome = ::Data.define(:name, :queued, :reason) do
        # Returns the outcome as the Admin API answers it.
        def to_payload = { name: name, queued: queued, reason: reason }
      end

      # Writes +event+ of the manual feed +feed+ as a +pending+ line of the
      # general delivery log (WarpEngine::Feeds::FeedDelivery); older pending
      # publishes of the same software become +skipped+. Returns the line.
      def hold(feed:, event:)
        line = FeedDeliveryRepository.create!(feed_key: feed.key, direction: "outbound", status: "pending", event: event.kind.to_s,
                                              software_id: event.software&.id, release_id: event.release&.id,
                                              subject: subject(event), message: "waits for the admin")
        if event.kind == :publish
          FeedDeliveryRepository.skip_pending(feed.key, event.software.id, except_id: line.id, message: "superseded by #{line.subject}")
        end
        line
      end

      # Returns a Row for every kept software the feed's tag rule lets
      # through, by name. Raises NotPublishing.
      def status(feed:)
        check!(feed)
        softwares = Catalog::SoftwareRepository.by_name
        softwares = feed.tag_rule.apply(softwares) if feed.tag_rule
        publications = FeedPublicationRepository.by_software(feed.key)
        pending = FeedDeliveryRepository.pending_by_software(feed.key)
        softwares.to_a.map { |software| row(feed, software, publications[software.id], pending[software.id]) }
      end

      # Returns the Row of +software+ on the feed, whether or not the feed's
      # tag rule lets it through (then the Row's +reason+ says so). Raises
      # NotPublishing.
      def software_status(feed:, software:)
        check!(feed)
        row(feed, software, FeedPublicationRepository.find_for(feed.key, software.id),
            FeedDeliveryRepository.pending_by_software(feed.key)[software.id])
      end

      # Returns the newest +limit+ lines of the delivery log of +software+ on
      # the feed (WarpEngine::Feeds::FeedDelivery: status, HTTP status and the
      # store's answer), newest first. Raises NotPublishing.
      def software_deliveries(feed:, software:, limit: 5)
        check!(feed)
        FeedDeliveryRepository.recent_for_software(feed.key, software.id, limit: limit).to_a
      end

      # Sends the newest stable release of each software in +names+ through
      # the feed now, whatever its publish mode; the pending lines of those
      # softwares become +skipped+. Returns an Outcome per name. Raises NotPublishing.
      def publish(feed:, names:)
        check!(feed)
        Array(names).map(&:to_s).uniq.map do |name|
          software = Catalog::SoftwareRepository.find_kept_by_name(name)
          next Outcome.new(name: name, queued: false, reason: "no such software") if software.nil?

          send_publish(feed, software)
        end
      end

      # Sends the pending line +id+ of the feed (a publish or a removal) now.
      # Returns the Outcome. Raises NotPublishing and ActiveRecord::RecordNotFound.
      def release_pending(feed:, id:)
        check!(feed)
        line = FeedDeliveryRepository.pending(feed.key).find(id)
        software = Catalog::SoftwareRepository.find_any(line.software_id)
        return send_publish(feed, software) if line.event == "publish"

        event = Catalog::Event.new(kind: line.event.to_sym, software: software, release: nil, record: software, platform: nil, origin: :ci)
        feed.dispatch(event)
        line.update!(status: "skipped", message: "sent by the admin")
        Outcome.new(name: software.name, queued: true, reason: nil)
      end

      # Drops the pending line +id+ of the feed: it becomes +skipped+.
      # Returns the line. Raises NotPublishing and ActiveRecord::RecordNotFound.
      def drop_pending(feed:, id:)
        check!(feed)
        line = FeedDeliveryRepository.pending(feed.key).find(id)
        line.update!(status: "skipped", message: "dropped by the admin")
        line
      end

      # Sets the admin's publish mode of the feed: +auto+, +manual+ or +nil+
      # (back to the configured one). Returns the WarpEngine::Feeds::FeedSetting.
      # Raises NotPublishing and ActiveRecord::RecordInvalid for another mode.
      def set_mode(feed:, mode:)
        check!(feed)
        setting = FeedSettingRepository.find_or_initialize_for(feed.key)
        setting.update!(publish_mode: mode.presence)
        setting
      end

      private

      def check!(feed)
        raise NotPublishing, "the #{feed&.key} feed does not publish" unless feed&.class.respond_to?(:publishing?) && feed.class.publishing?
      end

      def send_publish(feed, software)
        release = feed.publishable_release(software)
        return Outcome.new(name: software.name, queued: false, reason: "no stable release") if release.nil?

        event = publish_event(software, release)
        reason = feed.rejection(event)
        return Outcome.new(name: software.name, queued: false, reason: reason) if reason

        feed.dispatch(event)
        FeedDeliveryRepository.skip_pending(feed.key, software.id, message: "sent by the admin")
        Outcome.new(name: software.name, queued: true, reason: nil)
      end

      def publish_event(software, release)
        Catalog::Event.new(kind: :publish, software: software, release: release, record: release, platform: software.platform, origin: :ci)
      end

      def row(feed, software, publication, pending)
        release = feed.publishable_release(software)
        reason = release.nil? ? "no stable release" : feed.rejection(publish_event(software, release))
        Row.new(software: software, release: release, publication: publication, pending: pending,
                state: state(release, publication, pending, reason), reason: reason)
      end

      def state(release, publication, pending, reason)
        return "pending" if pending
        return "published" if publication && release && publication.version == release.version
        return "outdated" if publication
        return "refused" if reason

        "not_published"
      end

      def subject(event)
        [ event.software&.name, event.release&.version ].compact.join(" ").presence || event.kind.to_s
      end
    end
  end
end
