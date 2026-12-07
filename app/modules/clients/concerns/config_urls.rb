module WarpEngine
  module Clients
    # Controller concern for the store engine endpoints
    # (<tt>/api/stores/:client/*</tt>): the addresses the installer, the store
    # config and the release answer name, worked out from the request.
    module ConfigUrls
      extend ActiveSupport::Concern

      private

      def client_configs = WarpEngine::Clients::ConfigService.new

      def catalog_url = "#{request.base_url}#{request.script_name}"

      def client_config_url(file) = "#{catalog_url}/api/stores/#{params[:client]}/#{file}"

      def release_path = "/api/stores/#{params[:client]}/release"

      def download_path(path) = "/api/download?#{{ path: path }.to_query}"
    end
  end
end
