module WarpEngine
  module Admin
    # The WarpEngine menu of ActiveAdmin's top bar, grouped with
    # ActiveAdmin's own nested menus: ROOT holds the software list and one
    # submenu per group (GROUPS), each page names its group with #parent.
    # A group without a visible page is left out by ActiveAdmin.
    #
    #   ActiveAdmin.register_page "Runtimes" do
    #     menu parent: WarpEngine::Admin::Menu.parent(:platform), label: "Runtimes"
    #   end
    #
    # A host page joins a group the same way, or sits on ROOT itself with
    # <tt>parent: WarpEngine::Admin::Menu::ROOT</tt>.
    module Menu
      # The label of the WarpEngine menu.
      ROOT = "WarpEngine".freeze

      # The groups of ROOT in their order, key to label.
      GROUPS = { catalog: "Catalog", platform: "Platform", feeds: "Feeds", access: "Access", system: "System" }.freeze

      # The priority of the first group; the software list (1) comes before the groups.
      GROUP_PRIORITY = 10

      class << self
        # Returns the +parent+ of a page in the group +group+ (a key of
        # GROUPS): <tt>["WarpEngine", label]</tt>. Raises KeyError for
        # another group.
        def parent(group) = [ ROOT, GROUPS.fetch(group) ]

        # Adds ROOT and its groups, in the order of GROUPS, to the ActiveAdmin
        # menu +menu+ (an ActiveAdmin::Menu) unless it has them. Returns +menu+.
        def build(menu)
          root = menu[ROOT] || menu.add(label: ROOT)
          GROUPS.values.each_with_index { |label, index| root[label] || root.add(label: label, priority: GROUP_PRIORITY + index) }
          menu
        end

        # Lets the default namespace of ActiveAdmin build ROOT and its groups
        # before the pages add themselves. Returns +nil+.
        def install
          application = ActiveAdmin.application
          application.namespace(application.default_namespace).build_menu { |menu| build(menu) }
          nil
        end
      end
    end
  end
end
