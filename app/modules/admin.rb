module WarpEngine
  # Administration: the Admin API (WarpEngine::Admin::Api, its OpenAPI
  # document and MCP server), the file manager and the SysInfo page. The
  # ActiveAdmin resources of a model live in the model's own module.
  #
  # The texts of the admin pages live in <tt>config/locales</tt>, in English
  # and Hungarian; #t reads them, WarpEngine::Admin::Language chooses the
  # language of a request.
  module Admin
    # The scope of the admin's texts in the locale files.
    TEXTS = "warp_engine.admin".freeze

    # Returns the text +key+ of the admin pages (under TEXTS) in the language
    # of the request, with +arguments+ filled in; the English one when the
    # language has none, or +default+ when given. A key ending in <tt>_html</tt>
    # is HTML: its arguments are escaped and the result is safe.
    #
    #   WarpEngine::Admin.t("softwares.queued", feed: "news") # => "Queued for news."
    def self.t(key, default: nil, **arguments)
      html = key.end_with?("_html")
      values = html ? arguments.transform_values { |value| ERB::Util.html_escape(value.to_s) } : arguments
      english = ->(_key, **_options) { I18n.t("#{TEXTS}.#{key}", locale: :en, **values) }
      text = I18n.t("#{TEXTS}.#{key}", default: default || english, **values).to_s
      html ? text.html_safe : text
    end
  end
end
