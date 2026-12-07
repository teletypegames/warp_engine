WarpEngine::Engine.routes.draw do
  get ".well-known/warp-engine", to: "feeds/well_known#show", format: false

  WarpEngine::Feeds.draw_routes(self)

  scope "api", as: "api" do
    get "builds",                 to: "publish/builds#index"
    get "softwares/:name/builds", to: "publish/software_builds#show"

    get  "ci/repositories",             to: "ci/repositories#index"
    get  "ci/repositories/:id/status",  to: "ci/repositories#show"
    post "ci/repositories/:id/trigger", to: "ci/pipeline_runs#create"
  end

  post "build/upload",  to: "publish/uploads#create"
  post "build/publish", to: "publish/publish#create"
  post "build/images",  to: "publish/images#create"
  post "build/images/upload", to: "publish/images#upload"
  delete "build/release", to: "publish/removals#destroy"
  post "build/runtime", to: "platform/runtimes#create"
  get  "build/config",  to: "publish/configs#show"
  post "build/config",  to: "publish/configs#create"
  post "build/check",  to: "publish/checks#create"
  get  "build/platforms",                       to: "platform/platforms#index"
  get  "build/platforms/:name",                 to: "platform/platforms#show"
  get  "build/platforms/:name/metadata-schema", to: "platform/platforms#metadata_schema"

  scope WarpEngine::Admin::Api.url_path, module: "admin", as: "api_admin", format: false do
    get  "openapi.json", to: "documents#openapi", defaults: { format: "json" }, as: :openapi
    get  "openapi.yaml", to: "documents#openapi", defaults: { format: "yaml" }, as: :openapi_yaml
    get  "docs",         to: "documents#docs", as: :docs
    post "mcp",          to: "mcp#create", as: :mcp
    match "mcp",         to: "mcp#method_not_allowed", via: %i[get delete]

    WarpEngine::Admin::Api::Registry.operations.each do |operation|
      constraints = operation.path_param_names.grep(/id\z/i).to_h { |name| [ name.to_sym, /\d+/ ] }
      match operation.path, to: "operations#execute", via: operation.verb,
                            defaults: { operation: operation.key }, constraints: constraints
    end
  end
end
