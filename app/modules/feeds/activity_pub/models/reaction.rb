module WarpEngine
  module Feeds
    class ActivityPub
      # A like or a boost of a post (table +ap_reactions+): its +kind+, the
      # remote +actor_uri+ and the +activity_uri+ that brought it. One per post,
      # kind and actor; nothing of the remote content is kept.
      class Reaction < ApplicationRecord
        self.table_name = "ap_reactions"

        # The kinds of reaction.
        KINDS = %w[like announce].freeze

        belongs_to :ap_note, inverse_of: :reactions, class_name: "WarpEngine::Feeds::ActivityPub::Note"

        validates :kind, inclusion: { in: KINDS }
        validates :actor_uri, presence: true
        validates :actor_uri, uniqueness: { scope: %i[ap_note_id kind] }

        ActiveSupport.run_load_hooks(:warp_engine_ap_reaction, self)
      end
    end
  end
end
