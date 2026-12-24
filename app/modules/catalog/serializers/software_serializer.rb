module WarpEngine
  module Catalog
    # Catalog view of a WarpEngine::Catalog::Software: id, timestamps (see
    # WarpEngine::TimestampFields), name, title, author, descriptions, license,
    # platform, status, category, +tags+ (the named tags, tag key to value
    # key, WarpEngine::Catalog::Software#tags), owner id, highlighted flag, +disabledKinds+
    # (WarpEngine::Catalog::Software#disabled_kinds: <tt>stores</tt> among them keeps
    # the store engines from offering it), external links,
    # the platform's links, the default image URL and the image gallery; and
    # for forking: +source+ (the source link with +url+, +ref+, +public+ and
    # +verifiedAt+, or +null+), +forksAllowed+ (WarpEngine::Catalog::Software#forkable?),
    # +forkOf+ (the parent's +engine+, +name+, +version+, +repo+ and +local+, or
    # +null+) and +forksCount+ (WarpEngine::Current#fork_count); +fediverse+:
    # its ActivityPub actor (+handle+ <tt>@name@domain</tt> and +url+), or
    # +null+ when it has none (WarpEngine::Current#fediverse_actor); +product+:
    # the other variants of the same program (+key+, +title+ and
    # +softwares+ with +name+, +title+, +platform+ and +latestVersion+), or
    # +null+ (WarpEngine::Current#product, WarpEngine::Catalog::ProductService).
    class SoftwareSerializer < Blueprinter::Base
      include TimestampFields

      field(:id)           { |sw| sw.id }
      field(:createdAt)    { |sw| sw.created_at&.utc&.strftime(TS_FORMAT) || GO_ZERO_TIME }
      field(:updatedAt)    { |sw| sw.updated_at&.utc&.strftime(TS_FORMAT) || GO_ZERO_TIME }
      field(:deletedAt)    { |sw| sw.deleted_at&.utc&.strftime(TS_FORMAT) }
      field :name
      field :title
      field :author
      field(:desc)         { |sw| sw.desc.to_s }
      field(:story)        { |sw| sw.story.to_s }
      field(:license)      { |sw| sw.license.to_s }
      field :platform
      field :status
      field :category
      field(:tags) { |sw| sw.tags }

      field(:ownerId) { |sw| sw.owner_id }
      field(:highlighted)  { |sw| sw.highlighted ? true : false }
      field(:disabledKinds) { |sw| sw.disabled_kinds }
      field(:links) { |sw| SoftwareLinkSerializer.render_as_hash(sw.links) }
      field(:source) { |sw|
        source = sw.source
        source && { url: source.url, ref: source.ref, public: source.public, verifiedAt: source.verified_at&.utc&.strftime(TS_FORMAT) }
      }
      field(:forksAllowed) { |sw| sw.forkable? }
      field(:forkOf) { |sw|
        sw.fork? ? { engine: sw.fork_of_engine, name: sw.fork_of_name, version: sw.fork_of_version, repo: sw.fork_of_repo,
                     local: Feeds::Forks.own?(sw.fork_of_engine) } : nil
      }
      field(:forksCount) { |sw| Current.fork_count(sw) }
      field(:product) { |sw| Current.product(sw) }
      field(:fediverse) { |sw|
        actor = Current.fediverse_actor(sw)
        actor && { handle: "@#{actor.handle}@#{Feeds::ActivityPub.domain}", url: actor.uri,
                   **Current.fediverse_counts(actor) }
      }
      field(:platformLinks) { |sw| PlatformLinkSerializer.render_as_hash(PlatformLinkRepository.for_platform(sw.platform)) }
      field(:imageUrl) { |sw|
        si = sw.software_images.detect(&:is_default?) || sw.software_images.first
        si ? Images.url_for(si.image_id) : nil
      }
      field(:images) { |sw|
        sw.software_images.map { |si|
          { url: Images.url_for(si.image_id), isDefault: si.is_default?, position: si.position }
        }
      }
    end
  end
end
