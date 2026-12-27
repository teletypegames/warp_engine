module WarpEngine
  module Admin
    module Api
      module Definitions
        # The +ci_repositories+ resource: the CI repositories (WarpEngine::Ci::Repository), syncing
        # them, listing and triggering their pipeline runs. Answers 503 while CI is not configured.
        module CiRepositories
          # Short name of WarpEngine::Admin::Api::Schema.
          S = Schema
          # Short name of Definitions::Schemas.
          X = Schemas

          # The answer while CI is not configured.
          UNAVAILABLE = { status: 503, message: "CI not configured" }.freeze #: unavailable_answer

          module_function

          # Declares the +ci_repositories+ resource on +api+: list, <tt>POST /ci_repositories/sync</tt>,
          # get, update, <tt>GET /ci_repositories/:id/runs</tt> and <tt>POST /ci_repositories/:id/trigger</tt>
          # (409 for an inactive CI repository).
          def define(api)
            api.resource(:ci_repositories, label: "CI repositories", condition: -> { WarpEngine.ci.configured? },
                                         unavailable: UNAVAILABLE, software: ->(ctx) { softwares(ctx) }) do |r|
              r.list "/ci_repositories", summary: "The CI repositories the engine knows", item: X.ci_repository,
                     filters: { platform: S.string, active: S.boolean },
                     sort: { repoName: :repo_name, lastPipelineAt: :last_pipeline_at } do |ctx|
                scope = Ci::CiRepositoryRepository.listing(platform: ctx[:platform], active: ctx[:active])
                ctx.list(scope, Ci::RepositoryAdminSerializer)
              end

              r.action :post, "/ci_repositories/sync", name: :sync, permission: :sync, summary: "Sync the repositories from the CI server",
                       item: X.ci_repository_sync do |ctx|
                result = Ci::RepositorySyncService.new.sync_all
                ctx.ok(result.transform_values { |records| Ci::RepositoryAdminSerializer.render_as_hash(records) })
              end

              r.get "/ci_repositories/:id", summary: "One CI repository", item: X.ci_repository do |ctx|
                ctx.ok(Ci::RepositoryAdminSerializer.render_as_hash(Ci::CiRepositoryRepository.find_kept(ctx.id)))
              end

              r.update "/ci_repositories/:id", summary: "Set a CI repository's platform or software", body: X.ci_repository_body,
                       item: X.ci_repository do |ctx|
                repository = Ci::CiRepositoryRepository.find_kept(ctx.id)
                repository.assign_attributes(ctx.attributes)
                ctx.ok(Ci::RepositoryAdminSerializer.render_as_hash(ctx.save!(repository)))
              end

              r.action :get, "/ci_repositories/:id/runs", name: :runs, summary: "The pipeline runs of a CI repository, newest first",
                       item: X.pipeline_run, many: true,
                       query: { page: S.integer("Page of the CI server's listing, from 1", minimum: 1) } do |ctx|
                repository = Ci::CiRepositoryRepository.find_kept(ctx.id)
                runs = Ci::RepositoryService.new.runs(repository, page: [ ctx[:page].to_i, 1 ].max)
                ctx.ok(runs.map(&:as_json))
              end

              r.action :post, "/ci_repositories/:id/trigger", name: :trigger, permission: :trigger, summary: "Start a pipeline run",
                       item: X.pipeline_run, body: S.object({ branch: S.string("Default: main") }) do |ctx|
                repository = Ci::CiRepositoryRepository.find_kept(ctx.id)
                raise Error.conflict("#{repository.full_name} is inactive") unless repository.active

                run = Ci::RepositoryService.new.trigger(repository, branch: ctx[:branch].presence || "main")
                ctx.ok(run.as_json)
              end
            end
          end

          # The softwares a call is about: the one of the CI repository, and the one
          # it would move to.
          def softwares(ctx)
            return [] unless ctx.key?(:id)

            current = Ci::CiRepositoryRepository.find_kept(ctx.id).software
            return [ current ] if ctx[:softwareId].nil?

            [ current, WarpEngine::Catalog::SoftwareRepository.find_kept(ctx[:softwareId]) ]
          end
        end
      end
    end
  end
end
