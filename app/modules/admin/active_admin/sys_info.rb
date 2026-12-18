ActiveAdmin.register_page "SysInfo" do
  menu parent: WarpEngine::Admin::Menu.parent(:system), label: "SysInfo"

  content title: "SysInfo" do
    render "warp_engine/admin/sys_info", sys_info: WarpEngine::Admin::SysInfoService.new(live: params[:live] != "0")
  end
end
