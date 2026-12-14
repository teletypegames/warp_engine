ActiveAdmin.register_page "Feed Publish" do
  menu parent: "WarpEngine", priority: 12, label: "Feed Publish",
       if: proc { WarpEngine::Feeds.publishing.any? }

  content title: "Feed Publish" do
    feeds = WarpEngine::Feeds.publishing
    feed = feeds.find { |candidate| candidate.key == params[:feed] } || feeds.first
    rows = feed ? WarpEngine::Feeds::PublishingService.new.status(feed: feed) : []
    preview = nil
    if feed && params[:preview].present?
      software = WarpEngine::Catalog::SoftwareRepository.find_kept_by_name(params[:preview])
      preview = software && WarpEngine::Feeds::SoftwareMetadataService.new.preview(feed: feed, software: software)
    end
    render "warp_engine/admin/feed_publish", feeds: feeds, feed: feed, rows: rows, preview: preview, preview_name: params[:preview]
  end

  controller do
    private

    def publishing_feed = WarpEngine::Feeds.publishing_feed(params[:feed])

    def back(notice: nil, alert: nil)
      redirect_to admin_feed_publish_path(feed: params[:feed]), notice: notice, alert: alert
    end
  end

  page_action :publish, method: :post do
    outcomes = WarpEngine::Feeds::PublishingService.new.publish(feed: publishing_feed, names: Array(params[:names]))
    queued, refused = outcomes.partition(&:queued)
    back(notice: "#{queued.size} queued.", alert: refused.map { |o| "#{o.name}: #{o.reason}" }.join(" · ").presence)
  rescue WarpEngine::Feeds::PublishingService::NotPublishing => e
    back(alert: e.message)
  end

  page_action :send_pending, method: :post do
    outcome = WarpEngine::Feeds::PublishingService.new.release_pending(feed: publishing_feed, id: params[:id])
    outcome.queued ? back(notice: "#{outcome.name} queued.") : back(alert: "#{outcome.name}: #{outcome.reason}")
  rescue WarpEngine::Feeds::PublishingService::NotPublishing, ActiveRecord::RecordNotFound => e
    back(alert: e.message)
  end

  page_action :drop_pending, method: :post do
    WarpEngine::Feeds::PublishingService.new.drop_pending(feed: publishing_feed, id: params[:id])
    back(notice: "Dropped.")
  rescue WarpEngine::Feeds::PublishingService::NotPublishing, ActiveRecord::RecordNotFound => e
    back(alert: e.message)
  end

  page_action :mode, method: :post do
    WarpEngine::Feeds::PublishingService.new.set_mode(feed: publishing_feed, mode: params[:mode])
    back(notice: "Publish mode saved.")
  rescue WarpEngine::Feeds::PublishingService::NotPublishing, ActiveRecord::RecordInvalid => e
    back(alert: e.message)
  end
end
