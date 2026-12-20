module WarpEngine
  module Feeds
    class Rss
      # The endpoints of the rss feed (WarpEngine::Feeds::Rss), under
      # <tt>/api/feeds/KEY</tt>. The routes only match when +KEY+ names an
      # rss feed that answers the request's host; its Rss::Builder answers
      # with <tt>application/atom+xml</tt>, cacheable for five minutes.
      class AtomController < ActionController::API
        include VersionHeader

        # <tt>GET /api/feeds/KEY/releases.atom</tt>: the newest releases;
        # <tt>?channel=</tt> narrows to one channel.
        def releases
          render_atom builder.releases(self_url: self_url, channel: params[:channel].presence)
        end

        # <tt>GET /api/feeds/KEY/software.atom</tt>: the newest software.
        def software
          render_atom builder.software(self_url: self_url)
        end

        # <tt>GET /api/feeds/KEY/software/NAME.atom</tt>: the releases of
        # the software +NAME+; an empty feed when it has none that may go out.
        def software_releases
          render_atom builder.releases(self_url: self_url, name: params[:name], subtitle: params[:name].to_s)
        end

        # <tt>GET /api/feeds/KEY/platform/PLATFORM.atom</tt>: the releases
        # of the platform +PLATFORM+; an empty feed for a platform the feed
        # does not carry.
        def platform
          render_atom builder.releases(self_url: self_url, platform: params[:platform], subtitle: params[:platform].to_s)
        end

        private

        def builder
          feed = Rss.serving(params[:feed], request) #: Rss
          feed.builder
        end

        def self_url = request.base_url + request.path

        def render_atom(body)
          expires_in 5.minutes, public: true
          render body: body, content_type: "application/atom+xml; charset=utf-8"
        end
      end
    end
  end
end
