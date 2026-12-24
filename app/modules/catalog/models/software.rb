module WarpEngine
  module Catalog
    # A title in the catalog (table +softwares+): unique +name+, +title+,
    # author, descriptions, license, +platform+ (one of
    # WarpEngine::Platform.names), +app+ (the platform variant, +cli+ or +gui+,
    # for a platform with variants; +nil+ otherwise), +status+ and +category+
    # (the values of the builtin named tags, see #status and #category),
    # +highlighted+ flag, optional +directory_name+ (its name on the platform's
    # directory), +disabled_kinds+ (the asset kinds it turns off, see
    # #disabled_kinds), its named tags (#tags, rows of
    # WarpEngine::Catalog::SoftwareTagging) and an optional polymorphic +owner+, the publisher.
    #
    # Has its gallery (+software_images+, +images+), kept +releases+ and their
    # +downloads+, kept +links+ (WarpEngine::Catalog::SoftwareLink), its kept +source+
    # (WarpEngine::Catalog::SoftwareSource), its +ci_repository+, the +forks+ other
    # engines announced (WarpEngine::Feeds::Forks::SoftwareFork) and its +sync_events+;
    # images, links, the source and releases are editable as nested attributes. Filter scopes:
    # +with_statuses+, +with_platform+, +with_category+, +with_tags+, +with_owner+ (each a
    # no-op for a blank value) and +search+ (title or name contains the text).
    # Soft-deletable; changes refresh the feeds (directories) of its platform.
    class Software < ApplicationRecord
      self.table_name = "softwares"

      include SoftDeletable
      include Feeds::FeedRefreshing
      include Feeds::RemovalNotifying

      belongs_to :owner, polymorphic: true, optional: true

      has_many :software_images, -> { ordered }, foreign_key: :software_id, dependent: :destroy, class_name: "WarpEngine::Catalog::SoftwareImage" # steep:ignore NoMethod
      has_many :images, through: :software_images
      has_many :releases, -> { kept }, foreign_key: :software_id, class_name: "WarpEngine::Catalog::Release"
      has_many :downloads, through: :releases
      has_many :links, -> { kept }, class_name: "WarpEngine::Catalog::SoftwareLink", foreign_key: :software_id, inverse_of: :software
      has_one :source, -> { kept }, class_name: "WarpEngine::Catalog::SoftwareSource", foreign_key: :software_id, inverse_of: :software
      has_one :ci_repository, -> { kept }, foreign_key: :software_id, class_name: "WarpEngine::Ci::Repository"
      has_many :forks, -> { kept }, class_name: "WarpEngine::Feeds::Forks::SoftwareFork", foreign_key: :software_id, inverse_of: :software
      has_many :sync_events, -> { order(created_at: :desc, id: :desc) }, foreign_key: :software_id, inverse_of: :software, class_name: "WarpEngine::Feeds::Sync::Event"
      has_many :taggings, class_name: "WarpEngine::Catalog::SoftwareTagging", foreign_key: :software_id, inverse_of: :software,
                          autosave: true, dependent: :delete_all

      accepts_nested_attributes_for :software_images, allow_destroy: true
      accepts_nested_attributes_for :links, allow_destroy: true
      accepts_nested_attributes_for :source, allow_destroy: true, reject_if: ->(attributes) { attributes["url"].blank? && attributes["id"].blank? }
      accepts_nested_attributes_for :releases, allow_destroy: true

      normalizes :fork_of_engine, with: ->(value) { Feeds::Forks.normalize_url(value) }
      normalizes :fork_of_name, :fork_of_version, :fork_of_repo, with: ->(value) { value.to_s.strip.presence }
      normalizes :product, with: ->(value) { value.to_s.strip.presence }
      normalizes :directory_name, with: ->(value) { value.to_s.strip.upcase.presence }
      normalizes :disabled_kinds, with: ->(value) { Platform.kind_list(value).presence }

      validates :name, presence: true, uniqueness: true
      validates :title, presence: true
      validates :platform, presence: true, inclusion: { in: ->(_) { Platform.names } }
      validate :app_of_platform
      validate :disabled_kinds_of_platform
      validate :tags_declared
      validate :required_tags_set
      validates :fork_of_name, presence: true, if: -> { fork_of_engine.present? }
      validates :product, length: { maximum: 128 }, allow_nil: true
      before_validation :drop_own_product
      validates :directory_name, length: { maximum: 32 }, format: { with: Names::PATTERN },
                             uniqueness: { scope: :platform, conditions: -> { kept } }, allow_nil: true

      before_validation :default_tags, on: :create

      scope :with_statuses, ->(keys) { keys.blank? ? all : with_tags(Tags::STATUS => Array(keys)) }
      scope :with_platform, ->(name) { name.blank? ? all : where(platform: name) }
      scope :with_category, ->(key) { key.blank? ? all : with_tags(Tags::CATEGORY => Array(key)) }
      scope :with_tags, lambda { |filter, internal = false|
        Tags.filter(filter, internal).reduce(all) do |scope, (tag, values)|
          table = arel_table
          taggings = SoftwareTagging.arel_table
          valued = taggings.project(taggings[:software_id]).where(taggings[:tag_key].eq(tag).and(taggings[:value_key].in(values - [ Tags::NONE ])))
          condition = table[:id].in(valued)
          if values.include?(Tags::NONE)
            tagged = taggings.project(taggings[:software_id]).where(taggings[:tag_key].eq(tag))
            condition = condition.or(table[:id].not_in(tagged))
          end
          scope.where(condition)
        end
      }
      scope :without_tags, lambda { |filter|
        Tags.filter(filter).reduce(all) do |scope, (tag, values)|
          table = arel_table
          taggings = SoftwareTagging.arel_table
          valued = taggings.project(taggings[:software_id]).where(taggings[:tag_key].eq(tag).and(taggings[:value_key].in(values - [ Tags::NONE ])))
          scope = scope.where(table[:id].not_in(valued))
          next scope unless values.include?(Tags::NONE)

          scope.where(table[:id].in(taggings.project(taggings[:software_id]).where(taggings[:tag_key].eq(tag))))
        end
      }
      scope :with_product, ->(key) { key.blank? ? all : where(product: key.to_s).or(where(name: key.to_s, product: nil)) }
      scope :in_products, ->(keys) { where(product: keys).or(where(name: keys, product: nil)) }
      scope :with_owner, ->(owner_id) { owner_id.blank? ? all : where(owner_id: owner_id) }
      scope :search, lambda { |text|
        next all if text.blank?

        pattern = "%#{sanitize_sql_like(text.to_s.strip)}%"
        where("softwares.title LIKE :q OR softwares.name LIKE :q", q: pattern)
      }

      class << self
        # Returns the ransack scopes the admin may filter on: one per declared
        # tag (Tags.scope_name), internal ones too, each defined on first use
        # as a call of +with_tags+ with that tag's value (Tags::NONE for none).
        def ransackable_scopes(_auth_object = nil) = Tags.all.map { |tag| define_tag_scope(tag.key) }

        # Returns the tag scopes, whose value ransack passes on as it came
        # (a value key such as +true+ stays a String).
        def ransackable_scopes_skip_sanitize_args = Tags.all.map { |tag| Tags.scope_name(tag.key) }

        private

        def define_tag_scope(key)
          name = Tags.scope_name(key)
          singleton_class.define_method(name) { |value| with_tags({ key => Array(value) }, true) } unless respond_to?(name) # steep:ignore NoMethod
          name
        end
      end

      # Whether the developer tools may offer a fork: the author allows it and
      # the source repository is known to be readable without a sign-in.
      def forkable?
        forks_allowed? && source&.public == true
      end

      # Whether this software is a fork of another one.
      def fork? = fork_of_engine.present? && fork_of_name.present?

      # Returns the key of the product this software is a variant of: its
      # +product+ (the +name+ of the main variant), or its own +name+ when it
      # has none (a software on its own, or the main variant itself).
      def product_key = product.presence || name.to_s

      # Returns the named tags of this software as a Hash of tag key to value
      # key, in the order the host declared them (WarpEngine::Catalog::Tags);
      # values of tags the host no longer declares are left out. The builtin
      # +status+ and +category+ are in it only when +builtin+ (they have
      # their own readers, #status and #category).
      #
      #   software.tags                # => { "origin" => "adaptation", "content" => "handwritten" }
      #   software.tags(builtin: true) # => { "status" => "released", "category" => "game", "origin" => ... }
      def tags(builtin: false)
        own = taggings.reject(&:marked_for_destruction?).to_h do |tagging|
          [ tagging.tag_key, tagging.value_key ] #: [String, String?]
        end
        Tags.ordered(own, builtin: builtin)
      end

      # Returns the status key (the builtin +status+ tag), or its default
      # (+development+ unless the host changes it) while none is set; +nil+
      # when the catalog has no +status+ tag.
      def status = tags(builtin: true)[Tags::STATUS] || Tags.find(Tags::STATUS)&.default

      # Sets the status (the builtin +status+ tag) to the key +value+; on a
      # catalog without the tag it fails the validation.
      def status=(value)
        self.tags = { Tags::STATUS => value }
      end

      # Returns the category key (the builtin +category+ tag), or +nil+.
      def category = tags(builtin: true)[Tags::CATEGORY]

      # Sets the category (the builtin +category+ tag) to the key +value+; blank removes it.
      def category=(value)
        self.tags = { Tags::CATEGORY => value }
      end

      # Sets named tags from +assignments+ (a Hash of tag key to value key, or
      # the String form WarpEngine::Catalog::Tags.parse reads), the builtin
      # +status+ and +category+ among them. Only the tags named change: a value replaces the tag's value, a blank value removes
      # it; the others are kept. Saved with the software (a change touches its
      # +updated_at+, so the feeds refresh); an undeclared tag or value fails
      # its validation.
      #
      #   software.update!(tags: { origin: "original", content: nil })
      def tags=(assignments)
        before = tags(builtin: true)
        Tags.parse(assignments).each do |tag, value|
          tagging = taggings.find { |row| row.tag_key == tag && !row.marked_for_destruction? }
          if value.nil?
            tagging&.mark_for_destruction
          elsif tagging
            tagging.value_key = value
          else
            taggings.build(tag_key: tag, value_key: value)
          end
        end
        return unless persisted? && tags(builtin: true) != before

        now = Time.current #: ActiveSupport::TimeWithZone
        self.updated_at = now
      end

      # Returns the asset kinds this software turns off, a list of Strings
      # (empty by default): kinds its platform does not require, and
      # WarpEngine::Platform::WEB for the web play. Its CI pipeline neither builds
      # nor uploads them, its releases are not expected to have them and the
      # catalog leaves them out (WarpEngine::Platform#without). Set from code
      # (an Array, or a String of names separated by commas or spaces), in the
      # admin, or by the CI marker's +disable+ key on publish.
      #
      #   software.update!(disabled_kinds: %w[web win_x64 linux_x64 mac_arm64])
      def disabled_kinds = super || []

      # Returns +true+ when the asset kind +kind+ (or WarpEngine::Platform::WEB)
      # is turned off (#disabled_kinds).
      def kind_disabled?(kind) = disabled_kinds.include?(kind.to_s)

      # Returns +true+ when the web play is turned off (#disabled_kinds).
      def web_disabled? = kind_disabled?(Platform::WEB)

      private

      def drop_own_product
        self.product = nil if product.present? && product == name
      end

      def feed_platform
        previous = saved_changes.fetch("platform", [])[0]
        previous.present? && previous != platform ? nil : platform
      end

      def default_tags
        set = tags(builtin: true)
        defaults = Tags.all.select { |tag| tag.default && !set.key?(tag.key) }.to_h do |tag|
          [ tag.key, tag.default ] #: [String, String?]
        end
        self.tags = defaults if defaults.any?
      end

      def required_tags_set
        set = tags(builtin: true)
        Tags.required.each { |tag| errors.add(:tags, "#{tag.key} must have a value") unless set.key?(tag.key) }
      end

      def app_of_platform
        return unless Platform.exists?(platform)

        definition = Platform.find(platform) #: Platform
        apps = definition.apps
        if apps.empty?
          errors.add(:app, "is not taken by the #{platform} platform") if app.present?
        elsif app.present? && !apps.include?(app)
          errors.add(:app, "must be one of #{apps.join(', ')}")
        end
      end

      def tags_declared
        taggings.each do |tagging|
          next if tagging.marked_for_destruction? || !(tagging.new_record? || tagging.value_key_changed?)
          next if Tags.valid?(tagging.tag_key, tagging.value_key)

          message = Tags.find(tagging.tag_key) ? "#{tagging.value_key} is not a value of #{tagging.tag_key}" : "#{tagging.tag_key} is not a tag"
          errors.add(:tags, message)
        end
      end

      def disabled_kinds_of_platform
        return if disabled_kinds.empty?

        platform = Platform.find(self.platform, app: app)
        return if platform.nil?

        allowed = platform.disableable_kinds
        unknown = disabled_kinds - allowed
        errors.add(:disabled_kinds, "can only name #{allowed.join(', ')} on #{platform.label} (not #{unknown.join(', ')})") if unknown.any?
      end

      ActiveSupport.run_load_hooks(:warp_engine_software, self)
    end
  end
end
