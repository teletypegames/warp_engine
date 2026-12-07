module WarpEngine
  module Feeds
    class ActivityPub
      # Admin API view of a WarpEngine::Feeds::ActivityPub::Note: id, actor, release (with the
      # software name and version), its address, when it was published,
      # whether it was delivered, the like and boost counts, and timestamps.
      class NoteAdminSerializer < Blueprinter::Base
        identifier :id
        field :ap_actor_id, name: :actorId
        field :release_id, name: :releaseId
        field(:softwareName) { |note| note.release&.software&.name }
        field(:version) { |note| note.release&.version }
        field(:url) { |note| ActivityPub.note_url(note.id) }
        field :published_at, name: :publishedAt
        field :delivered
        field :likes_count, name: :likesCount
        field :announces_count, name: :announcesCount
        field :deleted_at, name: :deletedAt
        include Admin::Timestamps
      end
    end
  end
end
