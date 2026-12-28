ActiveAdmin.register_page "Sync Runner" do
  menu parent: WarpEngine::Admin::Menu.parent(:feeds), label: proc { WarpEngine::Admin.t("sync_runner.title") }

  content title: proc { WarpEngine::Admin.t("sync_runner.title") } do
    form = WarpEngine::Feeds::Sync::RunnerForm.new(params)
    plan = nil
    error = nil
    if params[:preview].present?
      begin
        plan = WarpEngine::Feeds::Sync::SyncService.new.plan(form.criteria)
      rescue ArgumentError => e
        error = e.message
      end
    end
    render "warp_engine/admin/sync_runner", form: form, plan: plan, error: error
  end

  page_action :run, method: :post do
    form = WarpEngine::Feeds::Sync::RunnerForm.new(params)
    return redirect_to admin_sync_runner_path(form.to_params.merge(preview: 1)) if params[:preview].present?

    result = WarpEngine::Feeds::Sync::SyncService.new.run(form.criteria, peers: form.peers)
    if result.peers.empty?
      redirect_to admin_sync_runner_path(form.to_params), alert: WarpEngine::Admin.t("sync_runner.choose_peer")
    else
      redirect_to admin_sync_runner_path(form.to_params),
                  notice: WarpEngine::Admin.t("sync_runner.queued", pushes: result.queued, releases: result.releases.size, peers: result.peers.map(&:label).join(", "))
    end
  rescue WarpEngine::Feeds::Sync::SyncService::DisabledError, ArgumentError => e
    redirect_to admin_sync_runner_path(form&.to_params || {}), alert: e.message
  end
end
