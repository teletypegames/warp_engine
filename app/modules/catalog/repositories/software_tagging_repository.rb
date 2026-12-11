module WarpEngine
  module Catalog
    # Reads the named tag values of the softwares
    # (WarpEngine::Catalog::SoftwareTagging).
    #
    #   SoftwareTaggingRepository.value_counts("origin", softwares)
    class SoftwareTaggingRepository < ApplicationRepository
      # Returns WarpEngine::Catalog::SoftwareTagging.
      def self.model = SoftwareTagging

      # Returns how many of +softwares+ (a relation of
      # WarpEngine::Catalog::Software) carry each value of the tag +tag_key+: a
      # Hash of value key to count; the softwares without a value are counted
      # under the empty key.
      def value_counts(tag_key, softwares)
        total = softwares.count
        counts = scope.where(tag_key: tag_key.to_s, software_id: softwares.select(:id)).group(:value_key).count
        without = total - counts.values.sum
        without.positive? ? counts.merge("" => without) : counts
      end

      # Returns the rows whose tag the host does not declare, or whose value
      # is not one of the tag's (WarpEngine::Catalog::Tags), with their software.
      def orphans
        scope.includes(:software).order(:software_id, :tag_key).reject { |tagging| Tags.valid?(tagging.tag_key, tagging.value_key) }
      end
    end
  end
end
