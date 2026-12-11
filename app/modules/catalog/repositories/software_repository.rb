module WarpEngine
  module Catalog
    # Reads and writes the softwares (WarpEngine::Catalog::Software): the kept
    # ones by id or name, the admin listings and the counts the admin screens
    # show.
    #
    #   SoftwareRepository.find_kept_by_name!("impostor")
    #   SoftwareRepository.by_name.includes(:releases)
    class SoftwareRepository < ApplicationRepository
      # Returns WarpEngine::Catalog::Software.
      def self.model = Software

      # Returns the relation of the kept softwares.
      def kept = scope.kept

      # Returns an empty relation of softwares.
      def none = scope.none

      # Returns the newest kept software, newest first: those on +platforms+
      # (empty for all), at most +limit+.
      def newest(platforms: [], limit: 50)
        relation = scope.kept
        relation = relation.where(platform: platforms) if platforms.any?
        relation.order(created_at: :desc, id: :desc).limit(limit)
      end

      # Returns the kept software +id+. Raises ActiveRecord::RecordNotFound.
      def find_kept(id) = scope.kept.find(id)

      # Returns the kept software +id+, or +nil+.
      def find_kept_by_id(id) = scope.kept.find_by(id: id)

      # Returns the kept software named +name+, or +nil+.
      def find_kept_by_name(name) = scope.kept.find_by(name: name)

      # Returns the kept software named +name+. Raises ActiveRecord::RecordNotFound.
      def find_kept_by_name!(name) = scope.kept.find_by!(name: name)

      # Returns the software named +name+, kept or soft-deleted, or a new one
      # with that name (not saved).
      def find_or_initialize_by_name(name) = scope.find_or_initialize_by(name: name)

      # Returns the soft-deleted software named +name+ restored in memory, or a
      # new one (WarpEngine::SoftDeletable::ClassMethods#revive); not saved.
      def revive_by_name(name) = self.class.model.revive(name: name)

      # Returns the id of the software named +name+ (kept or not), or +nil+.
      def id_of(name) = scope.where(name: name).pick(:id)

      # Returns the id of the kept software named +name+, or +nil+.
      def kept_id_of(name) = scope.kept.where(name: name).pick(:id)

      # Returns the names of every software that has one, kept or not.
      def names = scope.where.not(name: nil).pluck(:name)

      # Returns the relation of the kept softwares ordered by +name+.
      def by_name = scope.kept.order(:name)

      # Returns the relation of the kept softwares ordered by +title+.
      def by_title = scope.kept.order(:title)

      # Returns the relation of the kept softwares with their releases loaded.
      def with_releases = scope.kept.includes(:releases)

      # Returns the relation of the kept softwares the Admin API lists: on
      # +platform+, with one of +statuses+, in +category+, with the named +tags+
      # (tag key to value keys, see WarpEngine::Catalog::Tags.filter) and matching the
      # +search+ text (each filter skipped when blank).
      def admin_listing(platform: nil, statuses: nil, category: nil, tags: {}, search: nil)
        scope.kept.with_platform(platform).with_statuses(statuses).with_category(category).with_tags(tags).search(search)
      end

      # Returns the relation of the kept softwares on the platforms +names+.
      def on_platforms(names) = scope.kept.where(platform: names)

      # Returns a Hash of platform name => count of the kept softwares on a
      # platform not in +names+.
      def counts_off_platforms(names) = scope.kept.where.not(platform: names).group(:platform).count

      # Returns a Hash of status key => count of the kept softwares.
      def counts_by_status = scope.kept.group(:status).count

      # Returns how many softwares (kept or not) carry the category +key+.
      def count_in_category(key) = scope.where(category: key).count

      # Returns how many kept softwares carry the category +key+.
      def count_kept_in_category(key) = scope.kept.where(category: key).count

      # Returns how many softwares (kept or not) carry the status +key+.
      def count_with_status(key) = scope.where(status: key).count

      # Returns how many kept softwares carry the status +key+.
      def count_kept_with_status(key) = scope.kept.where(status: key).count

      # Returns the kept softwares that turn off some asset kind, as an Array
      # (the column is set but may hold no kind).
      def with_disabled_kinds = scope.kept.where.not(disabled_kinds: nil).to_a

      # Returns the ids of the kept softwares owned by +owner_type+ and
      # +owner_id+.
      def kept_ids_owned_by(owner_type:, owner_id:) = scope.kept.where(owner_type: owner_type, owner_id: owner_id).pluck(:id)

      # Returns +true+ when a kept software other than +name+ on +platform+
      # uses the directory name +directory_name+.
      def directory_name_taken?(platform:, directory_name:, name:)
        scope.kept.where(platform: platform, directory_name: directory_name).where.not(name: name).exists?
      end
    end
  end
end
