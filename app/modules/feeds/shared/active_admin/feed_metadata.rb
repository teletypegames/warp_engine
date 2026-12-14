ActiveAdmin.register_page "Feed Metadata" do
  menu false

  content title: "Feed Metadata" do
    feed = WarpEngine::Feeds.publishing_feed(params[:feed])
    software = WarpEngine::Catalog::SoftwareRepository.find_kept_by_name(params[:software].to_s)
    if feed.nil? || software.nil? || feed.metadata_schema.nil?
      para "Choose a publishing feed with a metadata schema and a software from the Feed Publish page."
    else
      result = WarpEngine::Feeds::SoftwareMetadataService.new.preview(feed: feed, software: software)
      render "warp_engine/admin/feed_metadata", feed: feed, software: software, schema: feed.metadata_schema, result: result
    end
  end

  page_action :save, method: :post do
    feed = WarpEngine::Feeds.publishing_feed(params[:feed])
    software = WarpEngine::Catalog::SoftwareRepository.find_kept_by_name!(params[:software].to_s)
    data = params.fetch(:data, {}).to_unsafe_h
    WarpEngine::Feeds::SoftwareMetadataService.new.save(feed: feed, software: software, data: data)
    redirect_to admin_feed_metadata_path(feed: params[:feed], software: params[:software]), notice: "Saved."
  rescue WarpEngine::Feeds::SoftwareMetadataService::NoSchema, ActiveRecord::RecordNotFound => e
    redirect_to admin_feed_metadata_path(feed: params[:feed], software: params[:software]), alert: e.message
  end
end
