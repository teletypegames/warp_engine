module WarpEngine
  module Catalog
    # Checks the named tags (WarpEngine::Catalog::Tags) against the catalog:
    # which kept softwares miss a value of one, and which rows hold a tag or a
    # value no longer declared. <tt>rake warp_engine:tags:check</tt> prints it.
    class TagCheckService
      # What #check found: the declared +tags+ (WarpEngine::Catalog::Tags::Tag),
      # +missing+ (software name to the tag keys it has no value of, kept
      # softwares by title) and the +orphans+
      # (WarpEngine::Catalog::SoftwareTagging rows no longer declared).
      class Result < ::Data.define(:tags, :missing, :orphans)
        # Returns +true+ when no row is an orphan.
        def ok? = orphans.empty?
      end

      # Returns the Result.
      def check
        tags = Tags.all
        keys = tags.map(&:key)
        missing = {} #: Hash[String?, Array[String]]
        SoftwareRepository.by_title.includes(:taggings).each do |software|
          absent = keys - software.tags(builtin: true).keys
          missing[software.name] = absent if absent.any?
        end
        Result.new(tags: tags, missing: missing, orphans: SoftwareTaggingRepository.orphans)
      end
    end
  end
end
