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

      # The groups of ROOT in their order, key to the name the menu finds them
      # by, the same in every language; the label is the text <tt>menu.KEY</tt>
      # (WarpEngine::Admin.t).
      GROUPS = { catalog: "Catalog", platform: "Platform", feeds: "Feeds", access: "Access", system: "System" }.freeze

      # The priority of the first group; the software list (1) comes before the groups.
      GROUP_PRIORITY = 10

      class << self
        # Returns the +parent+ of a page in the group +group+ (a key of
        # GROUPS): <tt>["WarpEngine", name]</tt>. Raises KeyError for
        # another group.
        def parent(group) = [ ROOT, GROUPS.fetch(group) ]

        # Adds ROOT and its groups, in the order of GROUPS, to the ActiveAdmin
        # menu +menu+ (an ActiveAdmin::Menu) unless it has them. Returns +menu+.
        def build(menu)
          root = menu[ROOT] || menu.add(label: ROOT)
          GROUPS.each_with_index do |(key, name), index|
            root[name] || root.add(id: name, label: proc { Admin.t("menu.#{key}") }, priority: GROUP_PRIORITY + index)
          end
          menu
        end

        # Lets the default namespace of ActiveAdmin build ROOT and its groups
        # before the pages add themselves, and the language links
        # (WarpEngine::Admin::Language.add_links) in the utility menu. The
        # links are added once the menus are built: <tt>build_menu</tt> would
        # leave out ActiveAdmin's default items there. Returns +nil+.
        def install
          application = ActiveAdmin.application
          namespace = application.namespace(application.default_namespace)
          namespace.build_menu { |menu| build(menu) }
          namespace.instance_variable_get(:@menus).on_build do |menus|
            Language.add_links(menus.menu(:utility_navigation))
          end
          nil
        end
      end
    end
  end
end
