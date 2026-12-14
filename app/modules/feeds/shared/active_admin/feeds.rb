ActiveAdmin.register_page "Feeds" do
  menu parent: "WarpEngine", priority: 12, label: "Feeds", if: proc { WarpEngine::Feeds.publishing.any? }

  content title: "Feeds" do
    table_for WarpEngine::Feeds.publishing do
      column("Feed") { |feed| span feed.key, class: "we-mono" }
      column("Type") { |feed| feed.type }
      column("On") { |feed| status_tag(feed.enabled? ? "yes" : "no", class: feed.enabled? ? "yes" : "no") }
      column("Publish mode") do |feed|
        form_tag admin_feeds_mode_path, method: :post do
          hidden_field_tag(:feed, feed.key, id: nil) +
            select_tag(:mode, options_for_select([ [ "as configured (#{feed.configured_publish_mode})", "" ], %w[auto auto], %w[manual manual] ],
                                                 WarpEngine::Feeds::FeedSettingRepository.find_for(feed.key)&.publish_mode.to_s), id: nil) +
            submit_tag("Save", name: nil)
        end
      end
    end
    para "Publish, pending deliveries and the feed metadata are on each software's page.", class: "we-muted"
  end

  page_action :mode, method: :post do
    WarpEngine::Feeds::PublishingService.new.set_mode(feed: WarpEngine::Feeds.publishing_feed(params[:feed]), mode: params[:mode])
    redirect_to admin_feeds_path, notice: "Publish mode of #{params[:feed]} saved."
  rescue WarpEngine::Feeds::PublishingService::NotPublishing, ActiveRecord::RecordInvalid => e
    redirect_to admin_feeds_path, alert: e.message
  end
end
