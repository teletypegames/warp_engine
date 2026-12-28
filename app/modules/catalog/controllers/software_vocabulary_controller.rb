module WarpEngine
  module Catalog
    # The status, category and named tag vocabulary of the catalog.
    class SoftwareVocabularyController < ApiController
      resource_description do
        short "Catalog vocabulary"
      end

      api :GET, "/api/software/vocabulary", "The statuses, categories and named tags this catalog uses, with labels and order"
      desc <<~DESC
        The words a software's `status` and `category` may hold, as the host names and
        orders them. A client draws its filters from here rather than from a list of its
        own, so a host can add a status or rename a category without a client release.
        Both are optional: a catalog may have no status or no category, and then the list
        is empty and the software field null.
        `defaultVisible` says which statuses the `clients` audience lets through; `count`
        says how many visible softwares carry a category or a tag value. `audiences.clients`
        is the rule itself (`allow`, `deny`: `tag:value` lists); a store does not apply it
        but asks the catalog with `audience=clients`, so it never has to know the tags.
        The named tags are the host's: each has a closed list of values, a software carries
        at most one value of a tag. A value has its full `label`, the `badgeLabel` (one word
        or a hyphenated word, the text of a badge) and the `abbr` (at most four printable
        ASCII characters, for 40-column and text screens).

        The labels and descriptions are in the default language of the catalog, or in the one
        `lang` asks for; `GET /api/service` lists the `languages`. A text without a translation
        and a language the catalog does not have read the default language; `lang` of the answer
        says which one it is.
      DESC
      param :lang, String, desc: "Language of the texts (`hu`, `hu-HU`); the default language without it"
      returns code: 200, desc: "Statuses and categories" do
        property :api, Integer, desc: "Shape version of this JSON"
        property :lang, String, desc: "The language of the texts"
        property :statuses, Array, desc: "In display order" do
          property :key, String, desc: "The value a software's status holds"
          property :label, String, desc: "What to call it"
          property :badgeLabel, String, desc: "The text of a badge"
          property :abbr, String, desc: "At most four printable ASCII characters"
          property :position, Integer, desc: "Display order"
          property :defaultVisible, :boolean, desc: "The clients audience lets it through"
          property :badge, String, desc: "A style hint for the label, or null"
        end
        property :categories, Array, desc: "In display order" do
          property :key, String, desc: "The value a software's category holds"
          property :label, String, desc: "What to call it"
          property :badgeLabel, String, desc: "The text of a badge"
          property :abbr, String, desc: "At most four printable ASCII characters"
          property :position, Integer, desc: "Display order"
          property :count, Integer, desc: "Visible softwares carrying it"
        end
        property :tags, Array, desc: "The named tags, in display order" do
          property :key, String, desc: "The tag key, the key of a software's tags"
          property :label, String, desc: "What to call it"
          property :description, String, desc: "What it says, or null"
          property :position, Integer, desc: "Display order"
          property :values, Array, desc: "Its values, in display order" do
            property :key, String, desc: "The value key"
            property :label, String, desc: "The full name"
            property :badgeLabel, String, desc: "The text of a badge: one word or a hyphenated word"
            property :abbr, String, desc: "At most four printable ASCII characters"
            property :badge, String, desc: "A style hint for the badge, or null"
            property :position, Integer, desc: "Display order"
            property :count, Integer, desc: "Visible softwares carrying it"
          end
        end
        property :audiences, Hash, desc: "The rules a client may ask for by name" do
          property :clients, Hash, desc: "What a store lists by default" do
            property :allow, Array, desc: "tag:value entries a software must match"
            property :deny, Array, desc: "tag:value entries that keep a software out"
          end
        end
      end
      # <tt>GET /api/software/vocabulary</tt>.
      #
      # Renders WarpEngine::Catalog::SoftwareService#vocabulary: the statuses and
      # categories (the builtin tags' values; empty without the tag), the host's named
      # tags with their values in display order, and the +clients+ audience rule. The texts are in
      # the language of the +lang+ parameter.
      def show
        render json: SoftwareService.new.vocabulary(subject: current_subject, language: params[:lang])
      end
    end
  end
end
