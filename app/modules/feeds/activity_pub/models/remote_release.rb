module WarpEngine
  module Feeds
    class ActivityPub
      # A release another engine posted, from an engine the catalog follows,
      # kept by HailingFrequencies as a +feed+ post of the catalog's own actor
      # (table +hf_inbounds+): the post's +object_uri+ and +actor_uri+
      # (+author_uri+), the software's +software_name+ (+key+), the +page_url+
      # (+url+), the +notes+ (+text+), and in +data+ its +title+ and
      # +platform+, the +version+ and +channel+, the +play_url+ and
      # +image_url+ and the +assets+ (kind to address on that engine); then
      # +published_at+. Nothing is copied: the files stay on the other engine.
      # An administrator can set it +hidden+. Soft-deletable.
      class RemoteRelease < HailingFrequencies::Inbound
        include SoftDeletable

        # The keys of +data+ it reads and writes.
        DATA_KEYS = %w[title version channel platform play_url image_url assets].freeze

        alias_attribute :actor_uri, :author_uri
        alias_attribute :software_name, :key
        alias_attribute :page_url, :url
        alias_attribute :notes, :text

        validates :software_name, presence: true
        validate :version_is_present

        after_initialize { self.kind ||= "feed" }

        scope :of_engine, ->(engine_url) { where(kind: "feed").where(arel_table[:author_uri].matches("#{sanitize_sql_like(engine_url.to_s)}/%")) }
        scope :newest_first, -> { order(published_at: :desc, id: :desc) }

        DATA_KEYS.each do |name|
          define_method(name) do
            # @type self: RemoteRelease
            (data || {})[name]
          end
          define_method(:"#{name}=") do |value|
            # @type self: RemoteRelease
            self.data = (data || {}).merge(name => value)
          end
        end

        # Whether an administrator hid it.
        def hidden = hidden_at.present?

        # Hides it (+true+) or shows it again.
        def hidden=(value)
          now = Time.current #: ActiveSupport::TimeWithZone
          self.hidden_at = ActiveModel::Type::Boolean.new.cast(value) ? (hidden_at || now) : nil
        end

        # Returns the WarpEngine::Feeds::ActivityPub::RemoteFollow of its engine, or +nil+.
        def remote_follow
          return @remote_follow if defined?(@remote_follow)

          @remote_follow = RemoteFollow.of_engine.find { |follow| author_uri.to_s.start_with?("#{follow.engine_url}/") }
        end

        private

        def version_is_present
          errors.add(:version, "can't be blank") if version.blank?
        end

        ActiveSupport.run_load_hooks(:warp_engine_ap_remote_release, self)
      end
    end
  end
end
