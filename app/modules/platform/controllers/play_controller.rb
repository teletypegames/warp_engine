module WarpEngine
  class Platform
    # Serves the web player page of a release: the page template of the
    # runtime the release plays in, filled with the release's payload and the
    # binding's parameters (see WarpEngine::Platform::PlayService).
    class PlayController < ApiController
      # The headers that make a page cross-origin isolated, for a binding that
      # needs +SharedArrayBuffer+.
      ISOLATION_HEADERS = {
        "Cross-Origin-Opener-Policy" => "same-origin",
        "Cross-Origin-Embedder-Policy" => "require-corp"
      }.freeze

      resource_description do
        short "Web player"
        formats [ "html" ]
      end

      api :GET, "/play/:name/:version(/:binding)", "The web player page of a release"
      param :name, String, required: true, desc: "Software name"
      param :version, String, required: true, desc: "Release version"
      param :binding, String, required: false, desc: "A web binding key of the platform; the release's own when absent"
      returns code: 200, desc: "HTML page"
      error code: 403, desc: "The access policy refused the payload"
      error code: 404, desc: "The release does not play on the web (in that binding)"
      # <tt>GET /play/:name/:version(/:binding)</tt>.
      #
      # Renders the runtime's page as HTML, with the cross-origin isolation
      # headers when the binding needs them. Responds 404 when
      # WarpEngine::Platform::PlayService finds nothing to play and 403 when the access
      # policy refuses the payload.
      def show
        page = WarpEngine::Platform::PlayService.new.page(name: params[:name], version: params[:version],
                                                binding: params[:binding], subject: current_subject)
        response.headers.merge!(WarpEngine::Platform::PlayController::ISOLATION_HEADERS) if page.isolated?
        render html: WarpEngine::Platform::Runtime::Template.render(page.template, values(page)).html_safe
      rescue WarpEngine::Platform::PlayService::NotFound
        head :not_found
      end

      api :GET, "/play-preview/:platform(/:binding)", "A runtime page for a local build"
      param :platform, String, required: true, desc: "Platform name"
      param :binding, String, required: false, desc: "A web binding key of the platform; the default when absent"
      param :payload, String, required: true, desc: "message: the file is posted to the page"
      param :title, String, required: false, desc: "The page title"
      param :params, String, required: false, desc: "The runtime parameters as JSON (a metadata's web.params)"
      param :start, String, required: false, desc: "The program a launcher starts"
      param :category, String, required: false, desc: "The software's category; a joystick player starts on the keyboard outside its categories"
      returns code: 200, desc: "HTML page"
      error code: 400, desc: "The payload is not message, or params is not JSON"
      error code: 404, desc: "The platform does not play on the web (in that binding)"
      # <tt>GET /play-preview/:platform(/:binding)</tt>.
      #
      # Renders the runtime's page around a developer's local build, so it
      # plays in the runtime its release would. The page does not fetch the
      # build: it posts +warpengine.ready+ to its parent and plays the file
      # posted back to it, by its parent or by a script of its own (<tt>{ type:
      # "warpengine.payload", name, data }</tt>). A developer's tool serves the
      # page with the build itself (the WarpEngine Toolbox does). Responds 400
      # when +payload+ is not +message+ or +params+ is not JSON, and 404 when
      # WarpEngine::Platform::PlayService#preview finds nothing to play in.
      def preview
        return render plain: "payload must be message", status: :bad_request unless params[:payload] == "message"

        page = WarpEngine::Platform::PlayService.new.preview(platform: params[:platform], binding: params[:binding],
                                                   params: params[:params].present? ? JSON.parse(params[:params]) : nil)
        response.headers.merge!(WarpEngine::Platform::PlayController::ISOLATION_HEADERS) if page.isolated?
        render html: WarpEngine::Platform::Runtime::Template.render(page.template, preview_values(page)).html_safe
      rescue JSON::ParserError
        render plain: "params must be JSON", status: :bad_request
      rescue WarpEngine::Platform::PlayService::NotFound
        head :not_found
      end

      private

      def preview_values(page)
        {
          "title" => params[:title].presence || "Preview",
          "name" => "preview",
          "version" => "local",
          "payload_url" => "message",
          "runtime_url" => "#{file_path(path: page.runtime_version.path)}/",
          "isolated" => page.isolated?,
          "params" => page.params,
          "start" => params[:start].presence,
          "category" => params[:category].presence
        }
      end

      def values(page)
        {
          "title" => page.software.title.presence || page.software.name,
          "name" => page.software.name,
          "version" => page.release.version,
          "payload_url" => file_path(path: page.payload_path),
          "runtime_url" => "#{file_path(path: page.runtime_version.path)}/",
          "isolated" => page.isolated?,
          "params" => page.params,
          "start" => page.release.web_options.to_h["start"],
          "category" => page.software.category
        }
      end
    end
  end
end
