module WarpEngine
  module Admin
    module Api
      module Definitions
        # The +ci_repositories+ resource: the CI repositories (WarpEngine::Ci::Repository), syncing
        # them, listing and triggering their pipeline runs. Answers 503 while CI is not configured.
        module CiRepositories
          # Short name of AdminApi::Schema.
          S = WarpEngine::Admin::Api::Schema
          # Short name of Definitions::Schemas.
          X = WarpEngine::Admin::Api::Definitions::Schemas

          # The answer while CI is not configured.
          UNAVAILABLE = { status: 503, message: "CI not configured" }.freeze

          module_function

          # Declares the +ci_repositories+ resource on +api+: list, <tt>POST /ci_repositories/sync</tt>,
          # get, update, <tt>GET /ci_repositories/:id/runs</tt> and <tt>POST /ci_repositories/:id/trigger</tt>
          # (409 for an inactive CI repository).
          def define(api)
            api.resource(:ci_repositories, label: "CI repositories", condition: -> { WarpEngine.ci.configured? },
                                         unavailable: WarpEngine::Admin::Api::Definitions::CiRepositories::UNAVAILABLE) do |r|
              r.list "/ci_repositories", summary: "The CI repositories the engine knows", item: WarpEngine::Admin::Api::Definitions::CiRepositories::X.ci_repository,
                     filters: { platform: WarpEngine::Admin::Api::Definitions::CiRepositories::S.string, active: WarpEngine::Admin::Api::Definitions::CiRepositories::S.boolean },
                     sort: { repoName: :repo_name, lastPipelineAt: :last_pipeline_at } do |ctx|
                scope = WarpEngine::Ci::Repository.kept
                scope = scope.where(platform: ctx[:platform]) if ctx[:platform].present?
                scope = scope.where(active: ctx[:active]) if ctx.key?(:active)
                ctx.list(scope, WarpEngine::Ci::RepositoryAdminSerializer)
              end

              r.action :post, "/ci_repositories/sync", name: :sync, summary: "Sync the repositories from the CI server",
                       item: WarpEngine::Admin::Api::Definitions::CiRepositories::X.ci_repository_sync do |ctx|
                result = WarpEngine::Ci::RepositorySyncService.new.sync_all
                ctx.ok(result.transform_values { |records| WarpEngine::Ci::RepositoryAdminSerializer.render_as_hash(records) })
              end

              r.get "/ci_repositories/:id", summary: "One CI repository", item: WarpEngine::Admin::Api::Definitions::CiRepositories::X.ci_repository do |ctx|
                ctx.ok(WarpEngine::Ci::RepositoryAdminSerializer.render_as_hash(WarpEngine::Ci::Repository.kept.find(ctx.id)))
              end

              r.update "/ci_repositories/:id", summary: "Set a CI repository's platform or software", body: WarpEngine::Admin::Api::Definitions::CiRepositories::X.ci_repository_body,
                       item: WarpEngine::Admin::Api::Definitions::CiRepositories::X.ci_repository do |ctx|
                repository = WarpEngine::Ci::Repository.kept.find(ctx.id)
                repository.assign_attributes(ctx.attributes)
                ctx.ok(WarpEngine::Ci::RepositoryAdminSerializer.render_as_hash(ctx.save!(repository)))
              end

              r.action :get, "/ci_repositories/:id/runs", name: :runs, summary: "The pipeline runs of a CI repository, newest first",
                       item: WarpEngine::Admin::Api::Definitions::CiRepositories::X.pipeline_run, many: true,
                       query: { page: WarpEngine::Admin::Api::Definitions::CiRepositories::S.integer("Page of the CI server's listing, from 1", minimum: 1) } do |ctx|
                repository = WarpEngine::Ci::Repository.kept.find(ctx.id)
                runs = WarpEngine::Ci::RepositoryService.new.runs(repository, page: [ ctx[:page].to_i, 1 ].max)
                ctx.ok(runs.map(&:as_json))
              end

              r.action :post, "/ci_repositories/:id/trigger", name: :trigger, summary: "Start a pipeline run",
                       item: WarpEngine::Admin::Api::Definitions::CiRepositories::X.pipeline_run, body: WarpEngine::Admin::Api::Definitions::CiRepositories::S.object({ branch: WarpEngine::Admin::Api::Definitions::CiRepositories::S.string("Default: main") }) do |ctx|
                repository = WarpEngine::Ci::Repository.kept.find(ctx.id)
                raise WarpEngine::Admin::Api::Error.conflict("#{repository.full_name} is inactive") unless repository.active

                run = WarpEngine::Ci::RepositoryService.new.trigger(repository, branch: ctx[:branch].presence || "main")
                ctx.ok(run.as_json)
              end
            end
          end
        end
      end
    end
  end
end
