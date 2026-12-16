module WarpEngine
  module Feeds
    class ActivityPub
      # Reads and writes the blocked domains of the public receiving feeds:
      # the domain blocks of HailingFrequencies (HailingFrequencies::Block of
      # scope +domain+, table +hf_blocks+), shared with the host's own
      # fediverse actors.
      class BlockedDomainRepository < ApplicationRepository
        # The domain names a block may take.
        FORMAT = /\A[a-z0-9.-]+\z/

        # Returns the model the repository works on, HailingFrequencies::Block.
        def self.model = HailingFrequencies::Block

        # A repository over +scope+, by default the domain blocks.
        def initialize(scope = nil)
          super(scope || HailingFrequencies::Block.where(scope: "domain"))
        end

        # Blocks +domain+ (lowercased, a leading <tt>@</tt> dropped) for
        # +reason+. Returns the block. Raises ActiveRecord::RecordInvalid for a
        # malformed or already blocked domain.
        def block!(domain:, reason: nil)
          record = HailingFrequencies::Block.new(scope: "domain", value: domain.to_s.strip.downcase.delete_prefix("@"), reason: reason)
          record.errors.add(:value, "is not a domain name") unless record.value.match?(FORMAT) && record.value.length <= 255
          raise ActiveRecord::RecordInvalid, record if record.errors.any?

          record.save!
          record
        end

        # Returns the blocks.
        def listing = scope

        # Returns the blocked domain names.
        def domains = scope.pluck(:value)
      end
    end
  end
end
