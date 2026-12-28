ActiveAdmin.register_page "SysInfo" do
  menu parent: WarpEngine::Admin::Menu.parent(:system), label: proc { WarpEngine::Admin.t("sys_info.title") }

  content title: proc { WarpEngine::Admin.t("sys_info.title") } do
    render "warp_engine/admin/sys_info", sys_info: WarpEngine::Admin::SysInfoService.new(live: params[:live] != "0")
  end
end
