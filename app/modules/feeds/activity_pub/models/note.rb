module WarpEngine
  module Feeds
    class ActivityPub
      # The post of a release by its software's actor, kept by
      # HailingFrequencies (table +hf_items+), one per actor and release: its
      # +key+ names the release (<tt>warp_engine:release:ID</tt>), its address is
      # its own (<tt>BASE/ap/notes/N</tt>), it carries when it was
      # +published_at+, whether it was +delivered+ to the followers (a
      # backfilled post never is), and how many liked and boosted it
      # (+likes_count+, +announces_count+, kept from its reactions). The engine
      # writes its document from the release (Documents.note). Soft-deletable.
      class Note < HailingFrequencies::Item
        include SoftDeletable
        include OwnAddress

        self.address_kind = "notes"

        # The prefix of the +key+ of a release's post.
        KEY = "warp_engine:release:".freeze

        belongs_to :actor, class_name: "WarpEngine::Feeds::ActivityPub::Actor", inverse_of: :notes


        scope :of_releases, -> { where(arel_table[:key].matches("#{KEY}%")) }
        scope :newest_first, -> { order(published_at: :desc, id: :desc) }

        # Returns the +key+ of the post of the release +release_id+.
        def self.key_of(release_id) = "#{KEY}#{release_id}"

        # Gives each of +notes+ its release (with the software and its images)
        # in one query. Returns +notes+.
        def self.preload_releases(notes)
          releases = Catalog::Release.includes(software: :software_images).where(id: notes.map(&:release_id).compact).index_by(&:id) # steep:ignore BlockTypeMismatch
          notes.each { |note| note.release = releases[note.release_id] }
        end

        # Returns the id of its WarpEngine::Catalog::Release.
        def release_id = key.to_s.delete_prefix(KEY).to_i.nonzero?

        # Returns its WarpEngine::Catalog::Release (deleted ones too), or +nil+.
        def release
          return @release if defined?(@release)

          @release = release_id && Catalog::Release.includes(software: :software_images).find_by(id: release_id)
        end

        # Sets its WarpEngine::Catalog::Release (a preloaded one).
        attr_writer :release

        ActiveSupport.run_load_hooks(:warp_engine_ap_note, self)
      end
    end
  end
end
