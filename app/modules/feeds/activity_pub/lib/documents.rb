require "erb"

module WarpEngine
  module Feeds
    class ActivityPub
      # Builds the JSON documents of ActivityPub from the records: actors,
      # posts, activities, collections and the WebFinger answer. Every method
      # returns a Hash ready to render as JSON.
      module Documents
        # The JSON-LD context of every document: ActivityStreams, the security
        # vocabulary (public keys), the Mastodon extensions in use and the
        # engine's <tt>we:</tt> terms.
        CONTEXT = [
          "https://www.w3.org/ns/activitystreams",
          "https://w3id.org/security/v1",
          {
            "we" => NAMESPACE,
            "toot" => "http://joinmastodon.org/ns#",
            "manuallyApprovesFollowers" => "as:manuallyApprovesFollowers",
            "sensitive" => "as:sensitive",
            "Hashtag" => "as:Hashtag",
            "discoverable" => "toot:discoverable",
            "indexable" => "toot:indexable",
            "featured" => { "@id" => "toot:featured", "@type" => "@id" }
          }
        ].freeze

        # The terms of the <tt>we:</tt> namespace, served at <tt>/ap/context.jsonld</tt>.
        TERMS = {
          "we" => NAMESPACE,
          "software" => "we:software", "title" => "we:title", "version" => "we:version", "channel" => "we:channel",
          "platform" => "we:platform", "notes" => "we:notes", "kinds" => "we:kinds",
          "assets" => { "@id" => "we:assets", "@type" => "@json" },
          "playUrl" => { "@id" => "we:playUrl", "@type" => "@id" },
          "imageUrl" => { "@id" => "we:imageUrl", "@type" => "@id" },
          "engine" => { "@id" => "we:engine", "@type" => "@id" },
          "forkOf" => { "@id" => "we:forkOf", "@type" => "@json" },
          "tags" => { "@id" => "we:tags", "@type" => "@json" }
        }.freeze

        # The actor types: a software posts as a +Service+, the catalog as an +Application+.
        TYPES = { "software" => "Service", "instance" => "Application" }.freeze

        module_function

        # Returns the <tt>/ap/context.jsonld</tt> document.
        def context = { "@context" => TERMS }

        # The NodeInfo schema this engine answers with.
        NODEINFO_SCHEMA = "http://nodeinfo.diaspora.software/ns/schema/2.1".freeze

        # Returns the <tt>/.well-known/nodeinfo</tt> document: the link to #nodeinfo.
        def nodeinfo_links = { links: [ { rel: NODEINFO_SCHEMA, href: "#{ActivityPub.base_url}/ap/nodeinfo/2.1" } ] }

        # Returns the NodeInfo 2.1 document of this server.
        #
        # [actors] how many actors are on (the users NodeInfo counts)
        # [posts]  how many posts they have
        def nodeinfo(actors:, posts:)
          {
            version: "2.1",
            software: { name: "warp-engine", version: VERSION, homepage: "https://wiki.teletypegames.org/engines/warp-engine" },
            protocols: [ "activitypub" ], services: { inbound: [], outbound: [] }, openRegistrations: false,
            usage: { users: { total: actors, activeMonth: actors, activeHalfyear: actors }, localPosts: posts },
            metadata: { nodeName: instance_name }
          }
        end

        # Returns the WebFinger answer for the WarpEngine::Feeds::ActivityPub::Actor +actor+.
        def webfinger(actor)
          url = ActivityPub.actor_url(actor.id)
          {
            subject: "acct:#{actor.handle}@#{ActivityPub.domain}",
            aliases: [ url, page_of(actor) ].compact.uniq,
            links: [
              { rel: "self", type: CONTENT_TYPE, href: url },
              { rel: "http://webfinger.net/rel/profile-page", type: "text/html", href: page_of(actor) || url }
            ]
          }
        end

        # Returns the actor document of the WarpEngine::Feeds::ActivityPub::Actor +actor+: its
        # name, summary, icon, inboxes, collections and public key.
        def actor(actor)
          url = ActivityPub.actor_url(actor.id)
          software = actor.software
          {
            "@context" => CONTEXT,
            id: url, type: TYPES.fetch(actor.kind), preferredUsername: actor.handle,
            name: software ? software.title.presence || software.name : instance_name,
            summary: software ? paragraph(software.desc) : nil,
            url: page_of(actor) || url,
            inbox: "#{url}/inbox", outbox: "#{url}/outbox", followers: "#{url}/followers", featured: "#{url}/featured",
            endpoints: { sharedInbox: ActivityPub.shared_inbox_url },
            icon: image(software && image_url(software)),
            manuallyApprovesFollowers: false, discoverable: true, indexable: true,
            published: actor.created_at&.utc&.iso8601,
            publicKey: { id: key_id(actor), owner: url, publicKeyPem: actor.public_key }
          }.compact
        end

        # Returns the address of the public key of +actor+.
        def key_id(actor) = "#{ActivityPub.actor_url(actor.id)}#main-key"

        # Returns the post of the WarpEngine::Feeds::ActivityPub::Note +note+: a +Note+ with the
        # text (ActivityPub::Content), the default image, the hashtags and the
        # <tt>we:</tt> terms of the release; a +Tombstone+ once it is deleted
        # or its release is gone.
        def note(note, context: true)
          release = note.release
          software = release&.software
          return tombstone(note, context: context) if note.deleted_at || release.nil? || release.deleted_at || software.nil?

          actor_url = ActivityPub.actor_url(note.ap_actor_id)
          tags = hashtags(software)
          content = Content.render(ActivityPub.config.note_template, text_values(software, release, tags), tags: tags)
          body = {
            id: ActivityPub.note_url(note.id), type: "Note", attributedTo: actor_url,
            to: [ PUBLIC ], cc: [ "#{actor_url}/followers" ],
            published: note.published_at.utc.iso8601, url: page_of(note.ap_actor) || ActivityPub.note_url(note.id),
            content: content, contentMap: { "en" => content }, sensitive: false,
            attachment: [ image(image_url(software), alt: "#{software.title.presence || software.name} — cover") ].compact,
            tag: tags.map { |name, href| { type: "Hashtag", href: href, name: "##{name}" } }
          }
          body[:updated] = note.updated_at.utc.iso8601 if note.updated_at && note.updated_at > note.published_at + 60
          body.merge!(we_terms(software, release))
          context ? { "@context" => CONTEXT }.merge(body) : body
        end

        # Returns the <tt>we:</tt> terms of +release+ of +software+.
        def we_terms(software, release)
          assets = Catalog::ReleaseSerializer.assets_of(release).to_h do |asset|
            [ asset.kind, ActivityPub.absolute(Catalog::ReleaseSerializer.asset_path(release, asset.kind)) ]
          end
          {
            "we:engine" => ActivityPub.base_url, "we:software" => software.name, "we:title" => software.title,
            "we:version" => release.version, "we:channel" => release.channel, "we:platform" => software.platform,
            "we:notes" => release.try(:notes).presence, "we:kinds" => assets.keys.sort, "we:assets" => assets,
            "we:playUrl" => ActivityPub.absolute(Catalog::ReleaseSerializer.play_url(release)),
            "we:imageUrl" => image_url(software),
            "we:forkOf" => software.fork? ? { "engine" => software.fork_of_engine, "name" => software.fork_of_name } : nil,
            "we:tags" => software.tags.presence
          }.compact
        end

        # Returns a +Tombstone+ in place of the post +note+.
        def tombstone(note, context: true)
          body = { id: ActivityPub.note_url(note.id), type: "Tombstone" }
          context ? { "@context" => CONTEXT }.merge(body) : body
        end

        # Returns the +Create+ of the post +note+.
        def create(note)
          actor_url = ActivityPub.actor_url(note.ap_actor_id)
          {
            "@context" => CONTEXT, id: "#{ActivityPub.note_url(note.id)}/activity", type: "Create", actor: actor_url,
            published: note.published_at.utc.iso8601, to: [ PUBLIC ], cc: [ "#{actor_url}/followers" ],
            object: note(note, context: false)
          }
        end

        # Returns the +Update+ of the post +note+, its id made unique by the update time.
        def update(note)
          actor_url = ActivityPub.actor_url(note.ap_actor_id)
          {
            "@context" => CONTEXT, id: "#{ActivityPub.note_url(note.id)}#updates/#{note.updated_at.to_i}", type: "Update",
            actor: actor_url, to: [ PUBLIC ], cc: [ "#{actor_url}/followers" ], object: note(note, context: false)
          }
        end

        # Returns the +Delete+ of the post +note+.
        def delete(note)
          actor_url = ActivityPub.actor_url(note.ap_actor_id)
          {
            "@context" => CONTEXT, id: "#{ActivityPub.note_url(note.id)}#delete", type: "Delete", actor: actor_url,
            to: [ PUBLIC ], object: tombstone(note, context: false)
          }
        end

        # Returns the +Announce+ (boost) of the post +note+ by the catalog's actor +instance+.
        def announce(instance, note)
          instance_url = ActivityPub.actor_url(instance.id)
          {
            "@context" => CONTEXT, id: "#{ActivityPub.note_url(note.id)}/announce", type: "Announce", actor: instance_url,
            published: note.published_at.utc.iso8601, to: [ PUBLIC ], cc: [ "#{instance_url}/followers", ActivityPub.actor_url(note.ap_actor_id) ],
            object: ActivityPub.note_url(note.id)
          }
        end

        # Returns the +Update+ of the actor document of +actor+.
        def update_actor(actor)
          url = ActivityPub.actor_url(actor.id)
          { "@context" => CONTEXT, id: "#{url}#updates/#{actor.updated_at.to_i}", type: "Update", actor: url,
            to: [ PUBLIC ], object: actor(actor).except("@context") }
        end

        # Returns the +Delete+ of the actor +actor+ (its software is gone).
        def delete_actor(actor)
          url = ActivityPub.actor_url(actor.id)
          { "@context" => CONTEXT, id: "#{url}#delete", type: "Delete", actor: url, to: [ PUBLIC ], object: url }
        end

        # Returns the +Accept+ (or with +type+ <tt>"Reject"</tt> the +Reject+) of
        # the activity +follow+ (a Hash) sent to +actor+.
        def answer(actor, follow, type: "Accept")
          url = ActivityPub.actor_url(actor.id)
          { "@context" => CONTEXT, id: "#{url}##{type.downcase}s/#{SecureRandom.hex(8)}", type: type, actor: url,
            object: follow.slice("id", "type", "actor", "object") }
        end

        # Returns the +Follow+ of the remote actor +target+ (its address) by +actor+, with the id +id+.
        def follow(actor, target, id:)
          { "@context" => CONTEXT, id: id, type: "Follow", actor: ActivityPub.actor_url(actor.id), object: target }
        end

        # Returns the +Undo+ of the +Follow+ +id+ of +target+ by +actor+.
        def unfollow(actor, target, id:)
          url = ActivityPub.actor_url(actor.id)
          { "@context" => CONTEXT, id: "#{id}#undo", type: "Undo", actor: url,
            object: { id: id, type: "Follow", actor: url, object: target } }
        end

        # Returns an +OrderedCollection+ at +url+ of +total+ items whose first
        # page is <tt>url?page=1</tt> (none when empty).
        def collection(url, total)
          { "@context" => CONTEXT, id: url, type: "OrderedCollection", totalItems: total,
            first: total.positive? ? "#{url}?page=1" : nil }.compact
        end

        # Returns page +page+ of the collection at +url+ with +items+, linking
        # the next page when +more+.
        def page(url, page, items, more:)
          { "@context" => CONTEXT, id: "#{url}?page=#{page}", type: "OrderedCollectionPage", partOf: url,
            orderedItems: items, next: more ? "#{url}?page=#{page + 1}" : nil }.compact
        end

        # Returns the +featured+ collection at +url+ holding +notes+ (WarpEngine::Feeds::ActivityPub::Note records).
        def featured(url, notes)
          { "@context" => CONTEXT, id: url, type: "OrderedCollection", totalItems: notes.size,
            orderedItems: notes.map { |note| note(note, context: false) } }
        end

        # Returns the values of the placeholders of ActivityPub::Content for
        # +release+ of +software+ with the hashtags +tags+.
        def text_values(software, release, tags)
          notes = release.try(:notes).to_s
          own_summary = ActivityPub.own_metadata(software)["summary"].presence
          {
            title: software.title.presence || software.name, version: release.version,
            platform: Platform.find(software.platform)&.label || software.platform,
            beta: release.channel == Catalog::ReleaseChannel::BETA ? Content::BETA_LINE : "",
            summary: own_summary || Content.summary(notes.presence || software.desc), notes: notes, desc: software.desc.to_s,
            url: ActivityPub.software_page(software.name) || "", play_url: ActivityPub.absolute(Catalog::ReleaseSerializer.play_url(release)) || "",
            hashtags: tags.keys.map { |name| "##{name}" }.join(" ")
          }
        end

        # Returns the hashtags of +software+ as a Hash of name to the address
        # they link to (the host's site): the platform, the category,
        # the badge labels of the named tags Configuration#hashtag_tags names,
        # Configuration#hashtags and the software's own extra hashtags
        # (ActivityPub.own_metadata).
        def hashtags(software)
          tagged = Catalog::Tags.values_of(software.tags.slice(*Array(ActivityPub.config.hashtag_tags).map(&:to_s))).map(&:badge_label)
          own = ActivityPub.own_metadata(software)["hashtags"].to_s.split
          names = [ software.platform, software.category, *tagged, *Array(ActivityPub.config.hashtags), *own ].filter_map { |name| Content.hashtag(name) }
          href = Forks.normalize_url(WarpEngine.config.site_url) || ActivityPub.base_url
          names.uniq(&:downcase).to_h { |name| [ name.downcase, href ] }
        end

        # Returns the absolute address of the default image of +software+, or +nil+.
        def image_url(software)
          si = software.software_images.detect(&:is_default?) || software.software_images.first
          si && ActivityPub.absolute(Catalog::Images.url_for(si.image_id))
        end

        # Returns an +Image+ object for +url+ with the description +alt+, or +nil+ without a URL.
        def image(url, alt: nil)
          return nil if url.blank?

          { type: "Image", mediaType: media_type(url), url: url, name: alt }.compact
        end

        # Returns the media type of the image at +url+ by its extension (<tt>image/png</tt> when it has none known).
        def media_type(url)
          case File.extname(URI.parse(url).path.to_s).downcase
          when ".jpg", ".jpeg" then "image/jpeg"
          when ".gif" then "image/gif"
          when ".webp" then "image/webp"
          else "image/png"
          end
        rescue URI::InvalidURIError
          "image/png"
        end

        # Returns the public page of +actor+: its software's page, or +nil+.
        def page_of(actor)
          actor.software ? ActivityPub.software_page(actor.software.name) : Forks.normalize_url(WarpEngine.config.site_url)
        end

        # Returns the display name of the catalog's actor.
        def instance_name
          ActivityPub.config.instance_name.presence || WarpEngine.config.store_name.to_s.strip.presence || ActivityPub.domain
        end

        # Returns +text+ as one escaped HTML paragraph, or +nil+ for a blank one.
        def paragraph(text)
          flat = text.to_s.strip
          flat.empty? ? nil : "<p>#{ERB::Util.html_escape(flat)}</p>"
        end
      end
    end
  end
end
