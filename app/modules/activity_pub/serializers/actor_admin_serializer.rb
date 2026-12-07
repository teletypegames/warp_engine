module WarpEngine
  module ActivityPub
    # Admin API view of a WarpEngine::ActivityPub::Actor: id, kind, the software (id and
    # name), the handle and the full <tt>@name@domain</tt> address, its
    # ActivityPub address, the switch, how many follow it and how many posts
    # it has, and timestamps. The keys stay out.
    class ActorAdminSerializer < Blueprinter::Base
      identifier :id
      field :kind
      field :software_id, name: :softwareId
      field(:softwareName) { |actor| actor.software&.name }
      field :handle
      field(:address) { |actor| "@#{actor.handle}@#{WarpEngine::ActivityPub.domain}" }
      field(:url) { |actor| WarpEngine::ActivityPub.actor_url(actor.id) }
      field :enabled
      field(:followersCount) { |actor| actor.followers.count }
      field(:notesCount) { |actor| actor.notes.count }
      include WarpEngine::Admin::Timestamps
    end
  end
end
