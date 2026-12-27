ActiveAdmin.register_page "Tool Sign In" do
  menu false

  content title: "Tool sign-in" do
    code = params[:code].to_s
    grant = code.present? ? WarpEngine::Access::DeviceGrantRepository.find_pending_by_user_code(code) : nil
    grant = nil unless grant&.tool?
    allowed_scopes = grant ? WarpEngine::Access::DeviceGrantService.new.tool_scopes(grant, current_active_admin_user) : nil
    refused_scopes = Array(grant&.scopes) - Array(allowed_scopes)
    render "warp_engine/admin/tool_sign_in", code: code, grant: grant, refused_scopes: refused_scopes
  end

  page_action :approve, method: :post do
    WarpEngine::Access::DeviceGrantService.new.approve_tool(user_code: params[:code], admin: current_active_admin_user)
    redirect_to admin_tool_sign_in_path, notice: "Signed in. You can return to your tool."
  rescue WarpEngine::Access::DeviceGrantService::UnknownCode
    redirect_to admin_tool_sign_in_path, alert: "No pending tool sign-in has this code."
  rescue WarpEngine::Access::DeviceGrantService::NotAllowed => error
    redirect_to admin_tool_sign_in_path, alert: error.message
  end

  page_action :deny, method: :post do
    WarpEngine::Access::DeviceGrantService.new.deny_tool(user_code: params[:code])
    redirect_to admin_tool_sign_in_path, notice: "Sign-in denied."
  rescue WarpEngine::Access::DeviceGrantService::UnknownCode
    redirect_to admin_tool_sign_in_path, alert: "No pending tool sign-in has this code."
  end
end
