module WarpEngine
  module Feeds
    class Forks
      # Reads and writes the announced forks (WarpEngine::Feeds::Forks::SoftwareFork):
      # the kept ones, the ones waiting for moderation and the ones due for a
      # recheck.
      #
      #   SoftwareForkRepository.find_kept(params[:id])
      #   SoftwareForkRepository.due_since(7.days.ago).find_each { |link| recheck(link) }
      class SoftwareForkRepository < ApplicationRepository
        # Returns WarpEngine::Feeds::Forks::SoftwareFork.
        def self.model = SoftwareFork

        # Returns the relation of the kept forks.
        def kept = scope.kept

        # Returns +true+ when there is a kept fork.
        def any_kept? = scope.kept.exists?

        # Returns the kept fork +id+. Raises ActiveRecord::RecordNotFound.
        def find_kept(id) = scope.kept.find(id)

        # Returns how many kept forks wait for moderation (+pending+).
        def pending_count = scope.pending.count

        # Returns the kept fork matching +keys+ (its unique key: +software_id+,
        # +engine_url+, +name+); else the soft-deleted one restored in memory
        # (WarpEngine::SoftDeletable::ClassMethods#revive); else a new, unsaved one.
        def find_or_revive(keys) = scope.kept.find_by(keys) || self.class.model.revive(keys)

        # Returns the relation of the kept forks that are not +hidden+ and were
        # never checked or last checked before +time+.
        def due_since(time)
          visible = scope.kept.where.not(status: "hidden")
          visible.where(checked_at: nil).or(visible.where(checked_at: ...time))
        end
      end
    end
  end
end
