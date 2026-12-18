module WarpEngine
  class Configuration
    # The block of the <tt>feed :indie2go, type: :indie2go</tt> line of
    # WarpEngine::Configuration::DSL; every method writes one setting of
    # WarpEngine::Feeds::Indie2go::Configuration.
    #
    #   feed :indie2go, type: :indie2go do
    #     api_key ENV["INDIE2GO_API_KEY"]
    #     allowed_tags %w[publish_indie2go:true]
    #     ready_platforms tic80: :runtime_bundle, phaser: :html
    #     targets :web, :win64, :linux64
    #     picture_min_size 320, 180
    #     publish :manual
    #   end
    class Indie2goDSL
      # Creates a DSL writing into the WarpEngine::Feeds::Indie2go::Configuration +settings+.
      def initialize(settings)
        @settings = settings
      end

      # Sets the store's address, instead of https://indie2go.com.
      def base_url(value) = @settings.base_url = value&.to_s

      # Sets the upload key of the store; without one the feed is off.
      def api_key(value) = @settings.api_key = value&.to_s

      # Sets the platforms the store takes and the form of their web build,
      # platform name to +:html+ or +:runtime_bundle+.
      def ready_platforms(value = nil, **platforms) = @settings.ready_platforms = (value || {}).to_h.merge(platforms)

      # Sets the targets it sends (+:web+, +:win64+, +:linux64+), as arguments
      # or one Array; +:web+ always goes.
      def targets(*names) = @settings.targets = names.flatten.map(&:to_s)

      # Sets the <tt>tag:value</tt> pairs a title must have to go, as arguments or one Array.
      def allowed_tags(*pairs) = @settings.allowed_tags = pairs.flatten.map(&:to_s)

      # Sets the <tt>tag:value</tt> pairs that keep a title out, as arguments or one Array.
      def denied_tags(*pairs) = @settings.denied_tags = pairs.flatten.map(&:to_s)

      # Sets the publish mode: +:auto+ or +:manual+.
      def publish(mode) = @settings.publish = mode

      # Sets a software's page here, a format string with <tt>%{name}</tt>.
      def catalog_url(value) = @settings.catalog_url = value.to_s

      # Sets the smallest picture the store takes, as width and height or one Array.
      def picture_min_size(*size) = @settings.picture_min_size = size.flatten
    end
  end
end
