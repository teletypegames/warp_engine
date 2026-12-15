module WarpEngine
  module Feeds
    class Sync
      # Reads the sync peers (WarpEngine::Feeds::Sync::Peer): the kept ones, the ones
      # that take outbound pushes and the ones a caller paired.
      #
      #   PeerRepository.outbound.to_a
      #   PeerRepository.find_kept(params[:id])
      class PeerRepository < ApplicationRepository
        # Returns WarpEngine::Feeds::Sync::Peer.
        def self.model = Peer

        # Returns the relation of the kept peers.
        def kept = scope.kept

        # Returns the relation of the kept peers ordered by +label+.
        def by_label = scope.kept.order(:label)

        # Returns +true+ when there is a kept peer.
        def any_kept? = scope.kept.exists?

        # Returns the kept peer +id+. Raises ActiveRecord::RecordNotFound.
        def find_kept(id) = scope.kept.find(id)

        # Returns the kept peer +id+, or +nil+.
        def find_kept_by_id(id) = scope.kept.find_by(id: id)

        # Returns the kept peer whose label is +key+, else the one whose id
        # is +key+, or +nil+.
        def find_kept_by_label_or_id(key) = scope.kept.find_by(label: key.to_s) || find_kept_by_id(key)

        # Returns the relation of the kept peers that take outbound pushes,
        # narrowed to the peers +ids+ when any are given.
        def outbound(ids: nil)
          relation = scope.outbound
          ids.present? ? relation.where(id: ids) : relation
        end

        # Returns the relation of the outbound peers ordered by +label+.
        def outbound_by_label = scope.outbound.order(:label)

        # Returns the relation of the kept inbound peers +owner+ (a token's
        # owner) paired through the Admin API.
        def paired_inbound(owner) = scope.paired_by(owner).where(inbound_enabled: true)
      end
    end
  end
end
