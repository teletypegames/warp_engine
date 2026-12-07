module WarpEngine
  module Admin
    module Api
      module Definitions
        # The +downloads+ resource: the download log and its statistics.
        module Statistics
          # Short name of AdminApi::Schema.
          S = WarpEngine::Admin::Api::Schema
          # Short name of Definitions::Schemas.
          X = WarpEngine::Admin::Api::Definitions::Schemas

          module_function

          # Declares the +downloads+ resource on +api+: the filtered log, one download,
          # the summary, the top files and softwares and one software's statistics.
          def define(api)
            api.resource(:downloads, label: "Downloads") do |r|
              r.list "/downloads", summary: "The download log", item: WarpEngine::Admin::Api::Definitions::Statistics::X.download,
                     filters: {
                       filePath:  WarpEngine::Admin::Api::Definitions::Statistics::S.string("File path contains"),
                       software:  WarpEngine::Admin::Api::Definitions::Statistics::S.string("Software title contains"),
                       ipAddress: WarpEngine::Admin::Api::Definitions::Statistics::S.string("IP address contains"),
                       userAgent: WarpEngine::Admin::Api::Definitions::Statistics::S.string("User-Agent contains"),
                       referer:   WarpEngine::Admin::Api::Definitions::Statistics::S.string("Referer contains"),
                       feed:    WarpEngine::Admin::Api::Definitions::Statistics::S.string("Feed key, exactly; \"none\" for the catalog API"),
                       clientId:  WarpEngine::Admin::Api::Definitions::Statistics::S.string("Client-Id contains"),
                       from:      WarpEngine::Admin::Api::Definitions::Statistics::S.datetime("Downloaded at or after"),
                       to:        WarpEngine::Admin::Api::Definitions::Statistics::S.datetime("Downloaded before")
                     },
                     sort: { createdAt: :created_at }, default_sort: "-createdAt" do |ctx|
                ctx.list(filtered(ctx), WarpEngine::Catalog::DownloadAdminSerializer)
              end

              r.action :get, "/downloads/summary", name: :summary, summary: "Downloads in total, today, this week, this month",
                       item: WarpEngine::Admin::Api::Definitions::Statistics::X.download_summary do |ctx|
                ctx.ok(camelize(service.summary))
              end

              r.action :get, "/downloads/top_files", name: :top_files, summary: "The most downloaded files",
                       item: WarpEngine::Admin::Api::Definitions::Statistics::X.file_downloads, many: true,
                       query: { limit: WarpEngine::Admin::Api::Definitions::Statistics::S.integer("How many; 10 by default, 100 at most", minimum: 1) } do |ctx|
                ctx.ok(camelize(service.top_files(limit: limit(ctx, 10))))
              end

              r.action :get, "/downloads/top_softwares", name: :top_softwares, summary: "The most downloaded softwares",
                       item: WarpEngine::Admin::Api::Definitions::Statistics::X.software_downloads, many: true,
                       query: { limit: WarpEngine::Admin::Api::Definitions::Statistics::S.integer("How many; 5 by default, 100 at most", minimum: 1) } do |ctx|
                ctx.ok(camelize(service.top_softwares(limit: limit(ctx, 5))))
              end

              r.action :get, "/softwares/:id/download_stats", name: :software_stats,
                       summary: "Downloads of one software, by release and by file",
                       item: WarpEngine::Admin::Api::Definitions::Statistics::X.software_download_stats do |ctx|
                ctx.ok(camelize(service.for_software(WarpEngine::Catalog::Software.kept.find(ctx.id))))
              end

              r.get "/downloads/:id", summary: "One download", item: WarpEngine::Admin::Api::Definitions::Statistics::X.download do |ctx|
                ctx.ok(WarpEngine::Catalog::DownloadAdminSerializer.render_as_hash(WarpEngine::Catalog::Download.kept.find(ctx.id)))
              end
            end
          end

          # The kept downloads matching the filters of +ctx+ (substring matches, the exact feed key, software
          # title, +from+/+to+ times or dates; a +to+ date takes in the whole day). Raises a 400
          # Error for a malformed time.
          def filtered(ctx)
            scope = WarpEngine::Catalog::Download.kept.includes(:release)
            { filePath: :file_path, ipAddress: :ip_address, userAgent: :user_agent, referer: :referer, clientId: :client_id }.each do |param, column|
              scope = scope.where("downloads.#{column} LIKE ?", like(ctx[param])) if ctx[param].present?
            end
            if ctx[:feed].present?
              scope = scope.where(feed: ctx[:feed] == "none" ? nil : ctx[:feed])
            end
            if ctx[:software].present?
              scope = scope.joins(release: :software).where("softwares.title LIKE ?", like(ctx[:software]))
            end
            scope = scope.where(created_at: time(ctx[:from], :from)..) if ctx[:from].present?
            scope = scope.where(created_at: ...time(ctx[:to], :to, day_after: true)) if ctx[:to].present?
            scope
          end

          # A new WarpEngine::Catalog::DownloadStatsService.
          def service = WarpEngine::Catalog::DownloadStatsService.new

          # The +limit+ param of +ctx+, or +default+, clamped to 1..100.
          def limit(ctx, default)
            (ctx[:limit] || default).to_i.clamp(1, 100)
          end

          # Parses the ISO 8601 time or date +value+; a date is its midnight (UTC), or with
          # +day_after+ the next midnight. Raises a 400 Error naming the param +name+ when malformed.
          def time(value, name, day_after: false)
            text = value.to_s
            return Time.iso8601(text) unless text.match?(/\A\d{4}-\d{2}-\d{2}\z/)

            date = Date.iso8601(text)
            (day_after ? date + 1 : date).to_time(:utc)
          rescue ArgumentError, Date::Error
            raise WarpEngine::Admin::Api::Error.bad_request("#{name} must be an ISO 8601 time or date")
          end

          # +value+ with every hash key, at any depth, in lower camel case.
          def camelize(value)
            case value
            when Hash  then value.to_h { |key, item| [ key.to_s.camelize(:lower), camelize(item) ] }
            when Array then value.map { |item| camelize(item) }
            else value
            end
          end

          # A LIKE pattern matching +value+ anywhere, with its wildcards escaped.
          def like(value)
            "%#{ActiveRecord::Base.sanitize_sql_like(value.to_s.strip)}%"
          end
        end
      end
    end
  end
end
