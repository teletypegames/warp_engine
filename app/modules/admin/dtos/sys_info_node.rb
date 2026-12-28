module WarpEngine
  module Admin
    # One line of the tree of the SysInfo admin page
    # (WarpEngine::Admin::SysInfoService#tree).
    #
    # [key]      a stable id, unique on the page (the page remembers what is open by it)
    # [label]    what the line is about
    # [value]    what it is set to, a String (may be empty)
    # [status]   one of WarpEngine::Admin::SysInfoService::STATUSES
    # [chips]    short values shown as tags (kinds, platforms, URLs)
    # [hint]     a sentence that explains the value or how to fix it, or +nil+
    # [mono]     +true+ when the value is a path, URL or class name
    # [intro]    a group's one-line description, or +nil+
    # [icon]     a group's icon name, or +nil+
    # [children] the Node objects below it
    # [links]    links shown after the value, each a Hash with a +label+ and
    #            either an +href+ or a +route+ (a path helper of the engine's
    #            routes, resolved by the page)
    class SysInfoNode < Struct.new(:key, :label, :value, :status, :chips, :hint, :mono, :intro, :icon, :children, :links,
                                   keyword_init: true)
      # Builds a Node with the defaults: no value, no chips, no children, and
      # the status +info+ for a leaf, +off+ for a branch (whose children then
      # decide its rolled status).
      def initialize(**attributes)
        super
        self.value ||= ""
        self.chips ||= []
        self.children ||= []
        self.links ||= []
        self.status ||= children.any? ? "off" : "info"
        self.mono ||= false
      end

      # Returns +true+ when the Node has children.
      def branch? = children.any?

      # Returns its own status, or the worst of its own and its children's.
      def rolled_status
        ([ status ] + children.map(&:rolled_status)).max_by { |candidate| SysInfoService::RANK.fetch(candidate) } #: String
      end

      # Returns +true+ when the rolled status is +error+ or +warn+.
      def problem? = %w[error warn].include?(rolled_status)

      # Returns the Node objects at the ends of its branches (itself when it has none).
      def leaves = branch? ? children.flat_map(&:leaves) : [ self ]

      # Returns a short count of what is below it, e.g. <tt>6 settings · 1 to look at</tt>.
      def tally
        problems = leaves.select(&:problem?).size
        parts = [ Admin.t("sys_info.settings", count: leaves.size) ]
        parts << Admin.t("sys_info.to_look_at", count: problems) if problems.positive?
        parts.join(" · ")
      end
    end
  end
end
