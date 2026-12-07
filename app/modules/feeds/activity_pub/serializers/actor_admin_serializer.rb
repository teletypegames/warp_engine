module WarpEngine
  module Feeds
    class ActivityPub
      # Admin API view of a WarpEngine::Feeds::ActivityPub::Actor: id, kind, the software (id and
      # name), the handle and the full <tt>@name@domain</tt> address, its
      # ActivityPub address, the switch, how many follow it and how many posts
      # it has, and timestamps. The keys stay out.
      class ActorAdminSerializer < Blueprinter::Base
        identifier :id
        field :kind
        field :software_id, name: :softwareId
        field(:softwareName) { |actor| actor.software&.name }
        field :handle
        field(:address) { |actor| "@#{actor.handle}@#{ActivityPub.domain}" }
        field(:url) { |actor| ActivityPub.actor_url(actor.id) }
        field :enabled
        field(:followersCount) { |actor| actor.followers.count }
        field(:notesCount) { |actor| actor.notes.count }
        include Admin::Timestamps
      end
    end
  end
end
