require "active_support/concern"

module WarpEngine
  class Access
    # Asks for the right to every action of every ActiveAdmin controller, the
    # host's own pages included. ActiveAdmin itself checks the standard actions
    # and the page actions, but not a +collection_action+, a +batch_action+ or a
    # +member_action+ that looks its record up on its own.
    #
    # In the pages and their views #allowed_to? asks for a right by the name the
    # permission catalogue has for it. Does nothing while access control is off.
    module AdminGuard
      extend ActiveSupport::Concern

      # The actions ActiveAdmin checks the record of.
      STANDARD_ACTIONS = %w[index show new create edit update destroy].freeze

      included do
        # @type self: singleton(ActionController::Base)
        before_action :guard_access!
        helper_method :allowed_to?
      end

      # Puts WarpEngine::Access::AdminAuthorization and the 403 page in place in
      # ActiveAdmin, each unless the host set its own.
      def self.install
        settings = ::ActiveAdmin.application #: untyped
        settings.authorization_adapter = "WarpEngine::Access::AdminAuthorization" if settings.authorization_adapter == ::ActiveAdmin::AuthorizationAdapter
        return unless settings.on_unauthorized_access == :rescue_active_admin_access_denied

        settings.on_unauthorized_access = lambda do |controller, error|
          WarpEngine.config.access_control.enabled? ? controller.send(:render_access_denied) : controller.send(:rescue_active_admin_access_denied, error)
        end
      end

      private

      # Returns whether the signed-in person may do +action+ on the catalogue's
      # +resource+; +software+ is the one the record belongs to.
      def allowed_to?(action, resource, software: nil)
        access_rights.allows?(action, resource, software: software)
      end

      # Stops the request with a 403 unless #allowed_to?.
      def require_right!(action, resource, software: nil)
        return if allowed_to?(action, resource, software: software)

        host = self #: untyped
        raise ::ActiveAdmin::AccessDenied.new(host.send(:current_active_admin_user), action, resource)
      end

      def access_rights
        host = self #: untyped
        @access_rights ||= Rights.of(host.send(:current_active_admin_user))
      end

      def guard_access!
        return unless WarpEngine.config.access_control.enabled?

        host = self #: untyped
        name = host.action_name
        return guard_batch!(host) if name == "batch_action"

        host.send(:authorize!, host.send(:action_to_permission, name), host.send(:active_admin_config))
        return if STANDARD_ACTIONS.include?(name) || host.params[:id].blank? || !host.respond_to?(:resource, true)

        host.send(:resource)
      end

      def guard_batch!(host)
        action = host.params[:batch_action].to_s.to_sym
        config = host.send(:active_admin_config)
        host.send(:authorize!, action, config)
        model = config.resource_class
        selected = { model.primary_key => host.params[:collection_selection] } #: Hash[untyped, untyped]
        model.where(selected).find_each { |record| host.send(:authorize!, action, record) }
      end

      # The action is renamed for the layout, so that it does not render the
      # filters, buttons and sidebars of the page the person may not see.
      def render_access_denied
        host = self #: untyped
        message = WarpEngine::Admin.t("access_denied.message")
        host.params[:action] = "access_denied"
        host.respond_to do |format|
          format.html { host.render "warp_engine/admin/access_denied", layout: "active_admin", status: :forbidden, locals: { message: message } }
          format.csv { host.render body: message, status: :forbidden }
          format.json { host.render json: { error: message }, status: :forbidden }
          format.xml { host.render xml: "<error>#{message}</error>", status: :forbidden }
          format.any { host.head :forbidden }
        end
      end
    end
  end
end
