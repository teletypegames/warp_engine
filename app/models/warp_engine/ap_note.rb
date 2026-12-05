module WarpEngine
  # The post of a release by its software's actor (table +ap_notes+), one
  # per actor and release: when it was +published_at+, whether it was
  # +delivered+ to the followers (a backfilled post never is), and how many
  # liked and boosted it (+likes_count+, +announces_count+, kept from
  # WarpEngine::ApReaction). Soft-deletable.
  class ApNote < ApplicationRecord
    self.table_name = "ap_notes"

    include SoftDeletable

    belongs_to :ap_actor, inverse_of: :notes
    belongs_to :release
    has_many :reactions, class_name: "WarpEngine::ApReaction", dependent: :delete_all, inverse_of: :ap_note

    validates :published_at, presence: true
    validates :release_id, uniqueness: { scope: :ap_actor_id }

    scope :newest_first, -> { order(published_at: :desc, id: :desc) }

    # Sets +likes_count+ and +announces_count+ from the reactions.
    def recount!
      counts = reactions.group(:kind).count
      update_columns(likes_count: counts.fetch("like", 0), announces_count: counts.fetch("announce", 0))
    end

    ActiveSupport.run_load_hooks(:warp_engine_ap_note, self)
  end
end
