module WarpEngine
  # Per-request memory of the engine (ActiveSupport::CurrentAttributes, reset
  # by Rails around every request and job): the installed runtime versions
  # the fork counts and the fediverse actors, read once however many releases and softwares a
  # catalog page serializes.
  class Current < ActiveSupport::CurrentAttributes
    # The kept WarpEngine::Platform::RuntimeVersion records with their components, or
    # +nil+ until #runtime_versions first loads them.
    attribute :installed_runtime_versions

    # The products of the softwares a catalog answer serializes, as a Hash of
    # software id to the payload of WarpEngine::Catalog::ProductService#payload,
    # or +nil+ outside such an answer.
    attribute :products

    # The fork counts as a Hash of software name to count, or +nil+ until
    # #fork_count first loads them.
    attribute :fork_counts

    # The enabled fediverse actors of the softwares as a Hash of software id
    # to WarpEngine::Feeds::ActivityPub::Actor, or +nil+ until #fediverse_actor first loads them.
    attribute :fediverse_actors

    # How many follow each fediverse actor and how many likes and boosts its
    # posts got, as a Hash of actor id to <tt>{ followers:, likes:, boosts: }</tt>,
    # or +nil+ until #fediverse_counts first loads them.
    attribute :fediverse_reactions

    # Returns how many follow +actor+ (a WarpEngine::Feeds::ActivityPub::Actor)
    # and how many likes and boosts its posts got, as
    # <tt>{ followers:, likes:, boosts: }</tt>.
    def fediverse_counts(actor)
      reactions = fediverse_reactions || (self.fediverse_reactions = load_fediverse_counts)
      reactions.fetch(actor.id, { followers: 0, likes: 0, boosts: 0 }) #: reactions
    end

    # Returns the enabled WarpEngine::Feeds::ActivityPub::Actor of +software+, or +nil+ (always
    # +nil+ while WarpEngine::Feeds::ActivityPub is off).
    def fediverse_actor(software)
      return nil unless Feeds::ActivityPub.enabled?

      actors = fediverse_actors || (self.fediverse_actors = Feeds::ActivityPub::ActorRepository.enabled_software_actors.index_by(&:software_id)) # steep:ignore BlockTypeMismatch
      actors[software.id]
    end

    # Returns the product +software+ is a variant of in the catalog answer
    # being serialized (#products), or +nil+.
    def product(software) = products&.[](software.id)

    # Returns how many forks of +software+ are listed: the kept softwares of
    # this engine that name it as their parent and its visible
    # WarpEngine::Feeds::Forks::SoftwareFork records.
    def fork_count(software)
      counts = fork_counts || (self.fork_counts = load_fork_counts)
      counts.fetch(software.name, 0)
    end

    # Returns the kept WarpEngine::Platform::RuntimeVersion records, components loaded.
    def runtime_versions
      self.installed_runtime_versions ||= Platform::RuntimeVersion.kept.includes(:runtime_components).to_a
    end

    # Returns the kept WarpEngine::Platform::RuntimeVersion with the id +id+, or +nil+.
    def runtime_version(id) = runtime_versions.find { |version| version.id == id }

    # Returns the WarpEngine::Platform::RuntimeVersion new releases of the runtime
    # +runtime+ (a WarpEngine::Platform::Runtime) get, as WarpEngine::Platform::Runtime#current_version
    # finds it, or +nil+.
    def current_runtime_version(runtime)
      own = runtime_versions.select { |version| version.name == runtime.name }
      chosen = runtime.chosen_version
      chosen ? own.find { |version| version.version == chosen } : own.max_by { |version| [ version.created_at, version.id ] }
    end

    private

    def load_fediverse_counts
      followers = Feeds::ActivityPub::FollowerRepository.counts_by_actor
      reactions = Feeds::ActivityPub::NoteRepository.reaction_totals_by_actor
      (followers.keys | reactions.keys).to_h do |id|
        likes, boosts = reactions.fetch(id, [ 0, 0 ])
        [ id, { followers: followers.fetch(id, 0), likes: likes, boosts: boosts } ] #: [Integer, reactions]
      end
    end

    def load_fork_counts
      counts = Hash.new(0) #: Hash[String, Integer]
      own = Feeds::Forks.engine_url
      if own
        own_forks = Catalog::Software.kept.where(fork_of_engine: own).group(:fork_of_name).count #: Hash[String, Integer]
        own_forks.each { |name, count| counts[name] += count }
      end
      listed = Feeds::Forks::SoftwareFork.visible.joins(:software).group("softwares.name").count #: Hash[String, Integer]
      listed.each { |name, count| counts[name] += count }
      counts
    end
  end
end
