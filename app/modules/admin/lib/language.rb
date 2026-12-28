require "active_support/concern"

module WarpEngine
  module Admin
    # The language of the admin: every action of an ActiveAdmin controller runs
    # in the one the person chose, the host's own pages included. The choice is
    # the PARAM of an address, which COOKIE remembers; without one the browser's
    # <tt>Accept-Language</tt> decides, and at last the default language.
    #
    # The languages are those of WarpEngine::Configuration#locales the admin's
    # texts exist in: English and Hungarian ship with the engine, a host adds
    # another with a locale file of its own under <tt>warp_engine.admin</tt>.
    # With a single language there is nothing to choose and no link.
    #
    # A controller of the host outside ActiveAdmin (its sign-in page) follows
    # the same choice by including this module.
    module Language
      extend ActiveSupport::Concern

      # The parameter that chooses the language of the admin.
      PARAM = :admin_lang

      # The cookie that remembers the choice.
      COOKIE = :we_admin_lang

      # How long COOKIE lives.
      REMEMBERED = 1.year

      class << self
        # Returns the codes of the languages the admin can be in, the
        # catalog's default first; English when it has none of the catalog's.
        def available
          Languages.available.select { |code| I18n.exists?("#{TEXTS}.language_name", code) }.presence || Languages::SHIPPED.first(1)
        end

        # Returns the first of +candidates+ (language codes, a regional one
        # counts as its language) the admin has, or +nil+.
        def pick(candidates)
          codes = candidates.compact.map { |candidate| candidate.to_s.strip.downcase }
          codes.flat_map { |code| [ code, code.split("-").first.to_s ] }.find { |code| available.include?(code) }
        end

        # Returns the language codes of the <tt>Accept-Language</tt> header
        # +header+, the most wanted first.
        def accepted(header)
          entries = header.to_s.split(",").map { |entry| entry.split(";q=") }
          entries.sort_by.with_index { |(_, weight), index| [ -(weight || 1).to_f, index ] }.map { |entry| entry.first.to_s }
        end

        # Returns the address of the page of +request+ in the language +code+.
        def address(request, code)
          "#{request.path if request.get?}?#{request.query_parameters.merge(PARAM.to_s => code).to_query}"
        end

        # Adds a link per language to +menu+ (an ActiveAdmin::Menu); a page
        # shows the ones of the other languages.
        def add_links(menu)
          available.each do |code|
            menu.add id: "we_language_#{code}", priority: 5,
                     label: proc { I18n.t("#{TEXTS}.language_name", locale: code) },
                     url: link_url(code),
                     html_options: { lang: code, title: I18n.t("#{TEXTS}.language_switch", locale: code) },
                     if: proc { I18n.locale.to_s != code }
          end
          menu
        end

        private

        # ActiveAdmin runs the proc in the page.
        def link_url(code)
          proc do
            page = self #: untyped
            Language.address(page.helpers.request, code)
          end
        end
      end

      private

      # Runs the action in #admin_language, its error pages and redirects too.
      def process_action(*)
        I18n.with_locale(admin_language) { super } # steep:ignore UnexpectedSuper
      end

      # Returns the language code of this request, and remembers a new choice.
      def admin_language
        host = self #: untyped
        chosen = Language.pick([ host.params[PARAM] ])
        host.send(:cookies)[COOKIE] = { value: chosen, expires: REMEMBERED, httponly: true, same_site: :lax, path: "/" } if chosen
        chosen || Language.pick([ host.send(:cookies)[COOKIE], *Language.accepted(host.request.headers["Accept-Language"]) ]) || Language.available.first.to_s
      end
    end
  end
end
