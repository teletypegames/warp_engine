module WarpEngine
  module Feeds
    class LlmsTxt
      # The documents of the llms_txt feed (WarpEngine::Feeds::LlmsTxt). The
      # routes only match when an llms_txt feed answers the request's host;
      # its LlmsTxt::Builder answers with <tt>text/markdown</tt>, cacheable
      # for five minutes.
      class DocumentsController < ActionController::API
        include VersionHeader

        # <tt>GET /llms.txt</tt>: the index.
        def index
          render_markdown builder.index
        end

        # <tt>GET /llms-full.txt</tt>: the index and every public title.
        def full
          render_markdown builder.full
        end

        private

        def builder
          feed = LlmsTxt.serving(request) #: LlmsTxt
          feed.builder(base_url: request.base_url + request.script_name.to_s)
        end

        def render_markdown(body)
          expires_in 5.minutes, public: true
          render body: body, content_type: "text/markdown; charset=utf-8"
        end
      end
    end
  end
end
