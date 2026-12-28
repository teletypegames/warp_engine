ActiveAdmin.register_page "Files" do
  menu parent: WarpEngine::Admin::Menu.parent(:system), label: proc { WarpEngine::Admin.t("files.menu") }

  content title: proc { WarpEngine::Admin.t("files.menu") } do
    service = WarpEngine::Admin::FileManagerService.new
    current_dir = params[:dir].to_s.presence || ""
    picker_mode = params[:picker].present?
    picker_field = params[:field].to_s

    begin
      entries = service.list(current_dir, with_download_counts: true)
    rescue ArgumentError
      entries = [] #: Array[WarpEngine::Admin::FileManagerService::entry]
    end

    if picker_mode
      text_node "<style>#header,#tabs,.footer,#title_bar,#utility_nav{display:none!important}#active_admin_content{margin:0;padding:0}#wrapper{margin:0}body{min-height:auto}</style>".html_safe
    end

    div class: "file-manager" do
      h2 do
        text_node WarpEngine::Admin.t("files.title")
        if picker_mode
          span WarpEngine::Admin.t("files.picker"), class: "we-muted"
        end
      end

      div class: "fm-breadcrumbs" do
        parts = current_dir.split("/").reject(&:blank?)
        picker_params = picker_mode ? { picker: 1, field: picker_field } : {} #: Hash[Symbol, untyped]

        a "#{File.basename(WarpEngine.config.file_container_path.to_s)}/", href: admin_files_path(picker_params)
        accumulated = ""
        parts.each do |part|
          accumulated = [ accumulated, part ].reject(&:blank?).join("/")
          a "#{part}/", href: admin_files_path(picker_params.merge(dir: accumulated))
        end
      end

      div class: "fm-actions fm-dropzone", id: "fm-page-dropzone" do
        form action: admin_files_upload_path, method: "post", enctype: "multipart/form-data", class: "fm-inline-form" do |_f|
          input type: "hidden", name: "authenticity_token", value: form_authenticity_token
          input type: "hidden", name: "dir", value: current_dir
          input type: "file", name: "file", required: true
          input type: "submit", value: WarpEngine::Admin.t("common.upload"), class: "fm-btn"
        end

        form action: admin_files_mkdir_path, method: "post", class: "fm-inline-form" do |_f|
          input type: "hidden", name: "authenticity_token", value: form_authenticity_token
          input type: "hidden", name: "dir", value: current_dir
          input type: "text", name: "name", placeholder: WarpEngine::Admin.t("files.new_folder"), required: true, class: "fm-text-input"
          input type: "submit", value: WarpEngine::Admin.t("files.create_folder"), class: "fm-btn"
        end
      end

      table class: "fm-table" do
        thead do
          tr do
            th WarpEngine::Admin.t("common.name")
            th WarpEngine::Admin.t("common.size"), style: "width:100px"
            th WarpEngine::Admin.t("common.dl"), style: "width:50px"
            th WarpEngine::Admin.t("files.modified"), style: "width:160px"
            th "", style: "width:#{picker_mode ? '160' : '120'}px"
          end
        end

        tbody do
          if current_dir.present?
            parent = File.dirname(current_dir)
            parent = "" if parent == "."
            picker_params = picker_mode ? { picker: 1, field: picker_field } : {} #: Hash[Symbol, untyped]

            tr do
              td do
                text_node WarpEngine::Admin::Icons.file_svg("..", directory: true)
                a "..", href: admin_files_path(picker_params.merge(dir: parent))
              end
              td ""
              td ""
              td ""
              td ""
            end
          end

          entries.each do |entry|
            tr do
              td do
                entry_params = picker_mode ? { picker: 1, field: picker_field } : {} #: Hash[Symbol, untyped]
                if entry[:type] == :directory
                  text_node WarpEngine::Admin::Icons.file_svg(entry[:name], directory: true)
                  a entry[:name], href: admin_files_path(entry_params.merge(dir: entry[:path]))
                else
                  text_node WarpEngine::Admin::Icons.file_svg(entry[:name])
                  span entry[:name]
                end
              end
              td do
                text_node(entry[:size] ? number_to_human_size(entry[:size]) : "")
              end
              td do
                if entry[:type] != :directory
                  count = entry[:downloads] || 0
                  span count.to_s, class: count.positive? ? "fm-count" : "fm-count fm-count-zero"
                end
              end
              td do
                text_node(entry[:mtime]&.strftime("%Y-%m-%d %H:%M") || "")
              end
              td class: "fm-entry-actions" do
                entry_id = entry[:path].parameterize

                if entry[:type] != :directory
                  a WarpEngine::Admin::Icons.svg(:download, label: WarpEngine::Admin.t("common.download")), href: "/file/#{entry[:path]}", class: "fm-icon-btn", title: WarpEngine::Admin.t("common.download"), download: entry[:name]
                end

                a WarpEngine::Admin::Icons.svg(:pencil, label: WarpEngine::Admin.t("files.rename")), href: "#", class: "fm-icon-btn", title: WarpEngine::Admin.t("files.rename"),
                  onclick: "var n=prompt('#{escape_javascript(WarpEngine::Admin.t("files.new_name"))}','#{escape_javascript(entry[:name])}');if(n){var f=document.getElementById('rename-#{entry_id}');f.querySelector('[name=new_name]').value=n;f.submit();}return false;"

                a WarpEngine::Admin::Icons.svg(:trash, label: WarpEngine::Admin.t("common.delete")), href: "#", class: "fm-icon-btn fm-icon-danger", title: WarpEngine::Admin.t("common.delete"),
                  onclick: "if(confirm('#{escape_javascript(WarpEngine::Admin.t("files.confirm_delete", name: entry[:name]))}')){document.getElementById('delete-#{entry_id}').submit();}return false;"

                if entry[:type] != :directory
                  a WarpEngine::Admin::Icons.svg(:chart, label: WarpEngine::Admin.t("files.stats")), href: admin_downloads_path(q: { file_path_cont: entry[:path] }), class: "fm-icon-btn", title: WarpEngine::Admin.t("files.stats")
                end

                if picker_mode
                  abs_path = File.join(WarpEngine.config.file_container_path, entry[:path])
                  a WarpEngine::Admin.t("common.select"), href: "#", class: "fm-btn fm-btn-select",
                    onclick: "var inp=window.parent.document.getElementById('#{escape_javascript(picker_field)}');if(inp){inp.value='#{escape_javascript(abs_path)}';}var ov=window.parent.document.querySelector('.fm-modal-overlay');if(ov){ov.remove();window.parent.document.body.style.overflow='';}return false;"
                end

                form action: admin_files_rename_path, method: "post", id: "rename-#{entry_id}", style: "display:none" do
                  input type: "hidden", name: "authenticity_token", value: form_authenticity_token
                  input type: "hidden", name: "path", value: entry[:path]
                  input type: "hidden", name: "new_name", value: ""
                  input type: "hidden", name: "dir", value: current_dir
                end

                form action: admin_files_delete_path, method: "post", id: "delete-#{entry_id}", style: "display:none" do
                  input type: "hidden", name: "authenticity_token", value: form_authenticity_token
                  input type: "hidden", name: "_method", value: "delete"
                  input type: "hidden", name: "path", value: entry[:path]
                  input type: "hidden", name: "dir", value: current_dir
                end
              end
            end
          end
        end
      end

      if entries.empty? && current_dir.blank?
        para WarpEngine::Admin.t("files.empty", path: WarpEngine.config.file_container_path), class: "we-muted we-empty"
      end
    end
  end

  page_action :list, method: :get do
    service = WarpEngine::Admin::FileManagerService.new
    dir = params[:dir].to_s.presence || ""
    begin
      entries = service.list(dir)
      render json: { entries: entries, dir: dir, root: WarpEngine.config.file_container_path.to_s,
                     rootName: File.basename(WarpEngine.config.file_container_path.to_s) }
    rescue ArgumentError => e
      none = [] #: Array[untyped]
      render json: { entries: none, dir: dir, error: e.message }
    end
  end

  page_action :ajax_upload, method: :post do
    service = WarpEngine::Admin::FileManagerService.new
    path = service.upload(params[:dir].to_s, params[:file], create: params[:create] == "1")
    render json: { ok: true, path: path }
  rescue => e
    render json: { ok: false, error: e.message }, status: 422
  end

  page_action :upload, method: :post do
    WarpEngine::Admin::FileManagerService.new.upload(params[:dir].to_s, params[:file])
    redirect_to_files notice: WarpEngine::Admin.t("files.uploaded")
  rescue => e
    redirect_to_files alert: WarpEngine::Admin.t("files.upload_failed", error: e.message)
  end

  page_action :mkdir, method: :post do
    WarpEngine::Admin::FileManagerService.new.mkdir(params[:dir].to_s, params[:name].to_s)
    redirect_to_files notice: WarpEngine::Admin.t("files.folder_created")
  rescue => e
    redirect_to_files alert: WarpEngine::Admin.t("files.folder_failed", error: e.message)
  end

  page_action :rename, method: :post do
    WarpEngine::Admin::FileManagerService.new.rename(params[:path].to_s, params[:new_name].to_s)
    redirect_to_files notice: WarpEngine::Admin.t("files.renamed")
  rescue => e
    redirect_to_files alert: WarpEngine::Admin.t("files.rename_failed", error: e.message)
  end

  page_action :delete, method: :delete do
    WarpEngine::Admin::FileManagerService.new.delete(params[:path].to_s)
    redirect_to_files dir: params[:dir].presence || parent_dir_of(params[:path]), notice: WarpEngine::Admin.t("common.deleted")
  rescue => e
    redirect_to_files alert: WarpEngine::Admin.t("files.delete_failed", error: e.message)
  end

  controller do
    private

    def redirect_to_files(dir: nil, notice: nil, alert: nil) # steep:ignore UndeclaredMethodDefinition
      target = admin_files_path(dir: dir || params[:dir], picker: params[:picker], field: params[:field]) # steep:ignore NoMethod
      redirect_to target, notice: notice, alert: alert # steep:ignore NoMethod
    end

    def parent_dir_of(path) # steep:ignore UndeclaredMethodDefinition
      parent = File.dirname(path.to_s)
      parent == "." ? "" : parent
    end
  end
end
