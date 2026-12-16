module WarpEngine
  module Feeds
    class ActivityPub
      # The releases of the engines this one follows over ActivityPub
      # (WarpEngine::Feeds::ActivityPub::RemoteRelease): links to the other engines, nothing
      # served from here.
      class RemoteReleasesController < ApiController
        resource_description do
          short "Releases of followed engines"
        end

        # The most releases one answer lists.
        LIMIT = 100

        api :GET, "/api/remote_releases", "The releases of the engines this one follows"
        desc "Public: what the engines this catalog follows over ActivityPub published, newest first. The files stay on those engines."
        param :limit, :number, required: false, desc: "At most this many (default and maximum #{LIMIT})"
        returns code: 200, desc: "JSON" do
          property :api, Integer, desc: "The catalog API version"
          property :releases, Array, desc: "Newest first: engine, software, title, version, channel, platform, pageUrl, playUrl, imageUrl, notes, assets, publishedAt"
        end
        error code: 404, desc: "ActivityPub or following other engines is off"
        # <tt>GET /api/remote_releases</tt>: renders +api+ and +releases+
        # (WarpEngine::Feeds::ActivityPub::RemoteService#listed: +engine+, +software+,
        # +title+, +version+, +channel+, +platform+, +pageUrl+, +playUrl+,
        # +imageUrl+, +notes+, +assets+, +publishedAt+), newest first; 404
        # while ActivityPub or following engines is off.
        def index
          return head(:not_found) unless ActivityPub.enabled? && ActivityPub.config.follow_engines

          limit = params[:limit].present? ? params[:limit].to_i.clamp(1, LIMIT) : LIMIT
          render json: { api: API_VERSION, releases: RemoteService.new.listed(limit: limit) }
        end
      end
    end
  end
end
