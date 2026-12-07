module WarpEngine
  module ActivityPub
    # The fediverse side of the catalog (WarpEngine::ActivityPub): which
    # softwares have an actor, the posts of their releases, and the activities
    # that go out when something is published, changed or removed. Everything
    # it sends is queued as a WarpEngine::ActivityPub::Delivery for
    # WarpEngine::ActivityPub::DeliveryJob.
    class CatalogService
      # What #backfill did: the +actors+ it created and the +notes+ it wrote
      # (or, on a dry run, would write), as <tt>"name version"</tt> lines.
      BackfillResult = ::Data.define(:actors, :notes)

      # Returns the catalog's own actor, created (with its keys) on first use,
      # under the configured handle.
      def instance_actor
        actor = Actor.kept.find_by(kind: "instance")
        handle = ActivityPub.config.instance_handle.to_s.downcase
        return Actor.create!(kind: "instance", handle: handle) if actor.nil?

        actor.update!(handle: handle) if actor.handle != handle
        actor
      rescue ActiveRecord::RecordNotUnique
        Actor.kept.find_by!(kind: "instance")
      end

      # Whether +software+ may have an actor: the public rule has nothing
      # against it (WarpEngine::Catalog::PublicRule: kept, of a status the
      # clients list by default, visible to anyone and not gated under the
      # access policy). A failing access policy is logged and counts as no.
      def eligible?(software)
        Catalog::PublicRule.new.software_reason(software).nil?
      rescue StandardError => e
        Rails.logger.error("[WarpEngine::ActivityPub] access policy: #{e.class}: #{e.message}")
        false
      end

      # Returns the actor of +software+: its kept WarpEngine::ActivityPub::Actor, or with
      # +create+ a new one under the handle its name gives (and +nil+ when the
      # name gives no valid, free, unreserved handle or the software is not
      # #eligible?).
      def actor_for(software, create: true)
        actor = Actor.kept.find_by(software_id: software.id)
        return actor if actor || !create || !eligible?(software)

        handle = Handle.from_name(software.name)
        return nil if handle.nil? || Handle.reserved?(handle)
        return nil if Actor.where(handle: handle).where.not(software_id: software.id).exists?

        revived = Actor.revive(software_id: software.id)
        revived.assign_attributes(kind: "software", handle: revived.handle.presence || handle)
        revived.save!
        revived
      rescue ActiveRecord::RecordNotUnique
        Actor.kept.find_by(software_id: software.id)
      end

      # Posts the release +release+ (after a publish): the first publish of a
      # version on a configured channel writes its WarpEngine::ActivityPub::Note and sends
      # a +Create+ to the software's followers and an +Announce+ from the
      # catalog's actor to its own; a later publish of the same version sends
      # an +Update+. Returns the note, or +nil+ when nothing goes out
      # (ActivityPub off, another channel, no eligible or enabled actor).
      def publish(release)
        return nil unless ActivityPub.enabled? && postable?(release)

        actor = actor_for(release.software)
        return nil unless actor&.enabled

        note = Note.find_by(ap_actor_id: actor.id, release_id: release.id)
        return post(actor, release) if note.nil?

        note.restore! if note.deleted_at
        note.touch
        deliver(actor, Documents.update(note), note_recipients(actor))
        note
      end

      # Takes back what +record+ was (after a soft delete): for a
      # WarpEngine::Catalog::Release its posts (+Delete+ to everyone who may have them),
      # for a WarpEngine::Catalog::Software its actor (+Delete+ of the actor, posts and
      # actor soft-deleted). Returns how many deliveries were queued.
      def remove(record)
        return 0 unless ActivityPub.enabled?

        case record
        when Catalog::Release then remove_release(record)
        when Catalog::Software then remove_software(record)
        else 0
        end
      end

      # Tells the followers of the actor of the software +software_id+ that its
      # profile changed (an +Update+ of the actor; after its images change).
      # Returns how many deliveries were queued.
      def update_actor(software_id)
        return 0 unless ActivityPub.enabled?

        actor = Actor.enabled.find_by(software_id: software_id)
        return 0 if actor.nil?

        actor.touch
        deliver(actor, Documents.update_actor(actor), actor.followers.to_a)
      end

      # Changes +actor+ with +attributes+ (+handle+, +enabled+) and tells its
      # followers with an +Update+. Returns the actor. Raises
      # ActiveRecord::RecordInvalid when it does not save.
      def change_actor(actor, attributes)
        actor.update!(attributes)
        deliver(actor, Documents.update_actor(actor), actor.followers.to_a) if ActivityPub.enabled?
        actor
      end

      # Writes the posts the catalog already has, without sending them: an
      # actor for every eligible software, and a WarpEngine::ActivityPub::Note (with the
      # release's own date, +delivered+ false) for every listed release on a
      # configured channel that has none. With +dry_run+ nothing is written.
      # Returns a BackfillResult.
      def backfill(dry_run: false)
        actors = []
        notes = []
        Catalog::Software.kept.includes(:releases).find_each do |software|
          next unless eligible?(software)

          actor = actor_for(software, create: false)
          if actor.nil?
            next if Handle.from_name(software.name).nil?

            actor = dry_run ? nil : actor_for(software)
            actors << software.name if dry_run || actor
          end
          backfill_notes(software, actor, dry_run, notes)
        end
        BackfillResult.new(actors: actors, notes: notes)
      end

      # Returns the kept, enabled WarpEngine::ActivityPub::Actor with the id +id+ whose
      # software (if any) is still #eligible?, or +nil+.
      def actor(id)
        actor = Actor.enabled.includes(software: :software_images).find_by(id: id)
        return nil if actor.nil? || (!actor.instance? && !eligible?(actor.software))

        actor
      end

      # Returns the actor of the WebFinger +resource+ (<tt>acct:name@domain</tt>
      # on this server's domain), or +nil+. The catalog's actor answers under
      # its handle even before it was first used.
      def actor_for_resource(resource)
        user, domain = Handle.parse_resource(resource)
        return nil if user.nil? || domain != ActivityPub.domain
        return instance_actor if user == ActivityPub.config.instance_handle.to_s.downcase

        found = Actor.enabled.find_by(handle: user)
        found && actor(found.id)
      end

      # Returns the kept WarpEngine::ActivityPub::Note with the id +id+ whose actor is
      # served (#actor), or +nil+; a deleted one with +deleted+ (for its
      # +Tombstone+).
      def note(id, deleted: false)
        scope = deleted ? Note.all : Note.kept
        note = scope.includes(release: { software: :software_images }).find_by(id: id)
        note && actor(note.ap_actor_id) ? note : nil
      end

      # Returns page +page+ (from 1) of the outbox of +actor+ as
      # <tt>[activities, more]</tt>: the +Create+ of its posts, newest first,
      # or for the catalog's actor the +Announce+ of every post.
      def outbox(actor, page:)
        scope = actor.instance? ? Note.kept.joins(:ap_actor).merge(Actor.enabled) : actor.notes
        notes = scope.newest_first.includes(release: { software: :software_images }).offset((page - 1) * PAGE_SIZE)
                     .limit(PAGE_SIZE + 1).to_a
        more = notes.size > PAGE_SIZE
        notes = notes.first(PAGE_SIZE)
        items = notes.map do |note|
          activity = actor.instance? ? Documents.announce(actor, note) : Documents.create(note)
          activity.except("@context")
        end
        [ items, more ]
      end

      # Returns how many posts the outbox of +actor+ holds.
      def outbox_size(actor)
        actor.instance? ? Note.kept.joins(:ap_actor).merge(Actor.enabled).count : actor.notes.count
      end

      # Returns the NodeInfo counts of this server as keywords for
      # WarpEngine::ActivityPub::Documents.nodeinfo: +actors+ (the enabled
      # actors) and +posts+ (their kept posts).
      def node_stats
        { actors: Actor.kept.enabled.count, posts: outbox_size(instance_actor) }
      end

      # Returns the pinned posts of +actor+: its newest kept note.
      def featured(actor)
        actor.instance? ? [] : actor.notes.newest_first.limit(1).to_a
      end

      # Queues +activity+ (a Hash) of +actor+ for every inbox of +recipients+
      # (records answering +delivery_inbox+ and +domain+ or +uri+), once per
      # inbox, leaving out blocked domains. Returns how many were queued.
      def deliver(actor, activity, recipients)
        payload = activity.to_json
        inboxes = recipients.map(&:delivery_inbox).compact.uniq
        inboxes.reject! { |inbox| ActivityPub.blocked?(ActivityPub.host_of(inbox)) }
        inboxes.each do |inbox|
          delivery = Delivery.create!(ap_actor: actor, activity_type: activity[:type].to_s,
                                                    activity_uri: activity[:id].to_s, inbox: inbox, payload: payload)
          DeliveryJob.perform_later(delivery.id)
        end
        inboxes.size
      end

      # Blocks +domain+ (a WarpEngine::ActivityPub::BlockedDomain with +reason+) and drops
      # the followers from it. Returns the record. Raises
      # ActiveRecord::RecordInvalid for a malformed or already blocked domain.
      def block_domain(domain:, reason: nil)
        record = BlockedDomain.create!(domain: domain, reason: reason)
        Follower.where(domain: record.domain).or(Follower.where("domain LIKE ?", "%.#{record.domain}")).delete_all
        record
      end

      # Deletes the delivery log lines older than
      # ActivityPub::Configuration#delivery_retention_days. Returns how many.
      def prune_deliveries
        days = ActivityPub.config.delivery_retention_days.to_i
        return 0 unless days.positive?

        Delivery.where(created_at: ...days.days.ago).delete_all
      end

      private

      def postable?(release)
        release.is_a?(Catalog::Release) && release.deleted_at.nil? &&
          Array(ActivityPub.config.channels).map(&:to_s).include?(release.channel)
      end

      def post(actor, release)
        note = Note.create!(ap_actor: actor, release: release, published_at: Time.current, delivered: true)
        deliver(actor, Documents.create(note), actor.followers.to_a)
        instance = instance_actor
        deliver(instance, Documents.announce(instance, note), instance.followers.to_a)
        note
      rescue ActiveRecord::RecordNotUnique
        Note.find_by(ap_actor_id: actor.id, release_id: release.id)
      end

      def remove_release(release)
        Note.kept.where(release_id: release.id).includes(:ap_actor).sum do |note|
          note.soft_delete!
          deliver(note.ap_actor, Documents.delete(note), note_recipients(note.ap_actor))
        end
      end

      def remove_software(software)
        actor = Actor.kept.find_by(software_id: software.id)
        return 0 if actor.nil?

        count = deliver(actor, Documents.delete_actor(actor), note_recipients(actor))
        actor.notes.each(&:soft_delete!)
        actor.soft_delete!
        count
      end

      def note_recipients(actor)
        actor.followers.to_a + instance_actor.followers.to_a
      end

      def backfill_notes(software, actor, dry_run, notes)
        channels = Array(ActivityPub.config.channels).map(&:to_s)
        software.releases.select { |release| channels.include?(release.channel) }.each do |release|
          next if actor && Note.exists?(ap_actor_id: actor.id, release_id: release.id)

          notes << "#{software.name} #{release.version}"
          next if dry_run || actor.nil?

          Note.create!(ap_actor: actor, release: release, published_at: release.created_at || Time.current, delivered: false)
        end
      end
    end
  end
end
