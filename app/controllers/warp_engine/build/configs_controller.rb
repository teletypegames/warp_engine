module WarpEngine
  # Namespace of the CI-facing build endpoints under <tt>/build</tt>: artifact
  # upload, release publishing and pipeline config generation.
  module Build
    # Generates CI pipeline configs for marker repos (a config holding only a
    # +platform:+ key and options) through the CI adapter's +pipeline_config+.
    class ConfigsController < ApiController
      resource_description do
        short "CI pipeline configs"
      end

      api :GET, "/build/config", "Preview the generated pipeline config for a platform"
      param :platform, String, required: true, desc: "Platform (a platform the CI adapter serves, e.g. tic80)"
      param :name, String, required: false, desc: "Software name substituted into the pipeline (default: example)"
      param :options, Hash, required: false, desc: "Marker options the platform's pipeline reads (e.g. build, release)"
      returns code: 200, desc: "Pipeline YAML (text/yaml)"
      error code: 404, desc: "Unknown platform"
      error code: 422, desc: "An option the platform does not take"
      # <tt>GET /build/config</tt>.
      #
      # [platform] the platform whose pipeline to render
      # [name]     the software name to put in it, +example+ by default
      # [options]  marker options the platform's pipeline reads
      #
      # Renders the generated pipeline as <tt>text/yaml</tt>, 404 for a
      # platform the CI adapter does not serve, or 422 with the problems of
      # +options+ (CI::InvalidMarker).
      def show
        config = render_config(platform: params[:platform], name: params[:name].presence || "example",
                               options: params[:options].respond_to?(:to_unsafe_h) ? params[:options].to_unsafe_h : {})
        return render json: { error: "Unknown platform" }, status: :not_found if config.nil?

        render plain: config, content_type: "text/yaml"
      rescue WarpEngine::CI::InvalidMarker => e
        render json: { error: e.message, problems: e.problems }, status: :unprocessable_entity
      end

      api :POST, "/build/config", "CI configuration extension endpoint"
      description <<~DESC
        Called by the CI server on every pipeline start (a signed request the CI adapter
        verifies). If the repo's config is a marker (has a `platform:` key), responds with
        the generated pipeline alone: the repo's other config files do not run. Otherwise
        responds 204 so the repo's own config runs. Keys of the marker besides `platform`
        and `name` are options the platform declares; any other key or value is refused.
      DESC
      returns code: 200, desc: %(JSON: the adapter's config response — for Woodpecker {"configs": [{"name": ..., "data": "<pipeline YAML>"}]})
      returns code: 204, desc: "Not a marker config — keep the repo's own configuration"
      error code: 403, desc: "Missing or invalid request signature"
      error code: 422, desc: "Marker requests an unknown platform, or an option the platform does not take"
      # <tt>POST /build/config</tt>, the CI server's configuration extension.
      #
      # Responds 403 when the CI adapter rejects the request signature, and 204
      # when the repo's config is not a marker, so the repo's own config runs.
      # For a marker, renders the adapter's config response with the generated
      # pipeline alone (the repo's other config files are dropped), or 422 when the
      # marker names an unknown platform or an option the platform does not take.
      def create
        unless ci.verify_config_request(request)
          return render json: { error: "Invalid signature" }, status: :forbidden
        end

        marker = ci.config_marker(params)
        return head :no_content if marker.nil?

        config = render_config(platform: marker[:platform], name: marker[:name], options: marker[:options])
        if config.nil?
          return render json: { error: "Unknown platform: #{marker[:platform]}" }, status: :unprocessable_entity
        end

        render json: ci.config_response(platform: marker[:platform], config: config)
      rescue WarpEngine::CI::InvalidMarker => e
        render json: { error: e.message, problems: e.problems }, status: :unprocessable_entity
      end

      private

      def ci
        WarpEngine.ci
      end

      def render_config(platform:, name:, options: nil)
        arguments = { platform: platform, name: name, update_server: ci.update_server.presence || request.base_url }
        arguments[:options] = options if options.present?
        ci.pipeline_config(**arguments)
      end
    end
  end
end
