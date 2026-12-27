module WarpEngine
  class Access
    # The authorization adapter of ActiveAdmin (an
    # <tt>ActiveAdmin::AuthorizationAdapter</tt> by its methods, as ActiveAdmin
    # may not be there when the engine loads). It turns a page, a model or a
    # record and an ActiveAdmin action into a resource and an action of the
    # permission catalogue and asks WarpEngine::Access::Rights. The engine puts
    # it in place itself (WarpEngine::Access::AdminGuard.install).
    #
    # A page or model the catalogue does not know is refused; the host adds its
    # own with +resource+ in the +access_control+ block.
    class AdminAuthorization
      # The actions of ActiveAdmin by the name the catalogue has for them.
      STANDARD = { new: :create, edit: :update }.freeze

      # The custom actions of the engine's pages whose name is no action of
      # their resource: resource to action to the resource and action asked for.
      # Any other unknown one counts as +update+.
      CUSTOM = {
        softwares:     { feed_publish: %i[feeds publish], feed_send_pending: %i[feeds publish], feed_drop_pending: %i[feeds publish],
                         feed_metadata: %i[feeds update] },
        forks:         { moderate: %i[forks moderate] },
        sync_peers:    { run: %i[sync_peers push], issue_inbound_token: %i[sync_peers issue_token] },
        files:         { list: %i[files read], upload: %i[files create], ajax_upload: %i[files create], mkdir: %i[files create],
                         delete: %i[files destroy] }
      }.freeze #: Hash[Symbol, Hash[Symbol, [Symbol, Symbol]]]

      # The pages open to everyone who can sign in: they only act in the person's own name.
      OPEN_PAGES = [ "Tool Sign In" ].freeze

      # Returns the names of the ActiveAdmin pages no resource of the catalogue
      # covers: nobody can open them while access control is on. For
      # <tt>rake warp_engine:access:check</tt>; the pages have to be loaded.
      def self.uncovered
        application = ::ActiveAdmin.application #: untyped
        adapter = new(nil, nil)
        application.namespaces.to_a.flat_map do |namespace|
          pages = namespace.resources.reject { |page| page.resource_name.to_s == "Comment" && !namespace.comments }
          pages.reject { |page| adapter.covered?(page) }.map { |page| page.resource_name.to_s }
        end
      end

      # [resource] the ActiveAdmin resource or page of the controller
      # [user]     who is signed in
      def initialize(resource, user)
        @resource = resource
        @user = user
      end

      # Returns the WarpEngine::Access::Rights of the person, looked up once a request.
      def rights
        @rights ||= Rights.of(@user)
      end

      # Returns whether the person may do +action+ on +subject+: a record, a
      # model, an ActiveAdmin page or, without one, what the controller is for.
      # Without a record an action allowed only on the own software counts as allowed.
      def authorized?(action, subject = nil)
        return true unless rights.controlled?

        subject = @resource if subject.nil?
        return true if OPEN_PAGES.include?(page_name(subject))

        permission = permission_for(subject)
        return false if permission.nil?

        name, needed = translate(permission, action.to_sym)
        return rights.allows_some?(needed, name) if class_of(subject) == subject || !page_name(subject).nil? || subject.respond_to?(:resource_class)

        rights.allows?(needed, name, software: software_of(subject))
      end

      # Returns whether the catalogue has a resource for the page +page+, or it is open to everyone.
      def covered?(page) = OPEN_PAGES.include?(page_name(page)) || !permission_for(page).nil?

      # Returns +collection+ as it is: reading is not narrowed to the own software.
      def scope_collection(collection, _action = nil) = collection

      private

      def translate(permission, action)
        action = STANDARD.fetch(action, action)
        return [ permission.name, action ] if permission.action?(action)

        custom = CUSTOM.dig(permission.name, action)
        return custom if custom
        return [ permission.name, :read ] if permission.name == :softwares && Admin::SoftwareTabs.member?(action)

        [ permission.name, :update ]
      end

      def permission_for(subject)
        catalogue = WarpEngine.config.access_control.permissions
        page = page_name(subject)
        return catalogue.values.find { |permission| permission.page == page } if page

        name = class_of(subject).name
        catalogue.values.find { |permission| permission.model == name } || (catalogue[:images] if name == Catalog::Images.model&.name)
      end

      def page_name(subject)
        return nil if subject.respond_to?(:resource_class) || !subject.respond_to?(:page_actions)

        subject.name.to_s
      end

      def class_of(subject)
        return subject.resource_class if subject.respond_to?(:resource_class)

        subject.respond_to?(:instance_methods) ? subject : subject.class
      end

      def software_of(record)
        return record if record.is_a?(Catalog::Software)
        return record.release&.software if record.is_a?(Catalog::ReleaseAsset)

        record.respond_to?(:software) ? record.software : nil
      end
    end
  end
end
