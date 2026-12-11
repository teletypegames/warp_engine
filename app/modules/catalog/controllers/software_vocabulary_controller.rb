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
        `defaultVisible` says which statuses a store lists when it has no preference of its
        own; `count` says how many visible softwares carry a category or a tag value.
        The named tags are the host's: each has a closed list of values, a software carries
        at most one value of a tag. A value has its full `label`, the `badgeLabel` (one word
        or a hyphenated word, the text of a badge) and the `abbr` (at most four printable
        ASCII characters, for 40-column and text screens).
      DESC
      returns code: 200, desc: "Statuses and categories" do
        property :api, Integer, desc: "Shape version of this JSON"
        property :statuses, Array, desc: "In display order" do
          property :key, String, desc: "The value a software's status holds"
          property :label, String, desc: "What to call it"
          property :position, Integer, desc: "Display order"
          property :defaultVisible, :boolean, desc: "Listed by default"
          property :badge, String, desc: "A style hint for the label, or null"
        end
        property :categories, Array, desc: "In display order" do
          property :key, String, desc: "The value a software's category holds"
          property :label, String, desc: "What to call it"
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
      end
      # <tt>GET /api/software/vocabulary</tt>.
      #
      # Renders WarpEngine::Catalog::SoftwareService#vocabulary: the statuses (key, label,
      # position, default visibility, badge), categories (key, label, position,
      # count of visible softwares) and named tags with their values in display order.
      def show
        render json: SoftwareService.new.vocabulary(subject: current_subject)
      end
    end
  end
end
