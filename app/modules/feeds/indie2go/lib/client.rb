require "net/http"
require "json"
require "digest"

module WarpEngine
  module Feeds
    class Indie2go
      # The HTTP side of the partner API: the three calls of one send, with
      # the feed's API key as a bearer token and no +Origin+ header.
      #
      #   client = Client.new(feed)
      #   client.metadata(body)                           # POST /warp-engine/metadata
      #   client.image(params, path, "image/png")         # POST /warp-engine/image
      #   client.artifact(params, zip_path)               # POST /warp-engine/artifact
      class Client
        # Raised when the partner answers a call with anything but a 2xx, or
        # not with JSON; +status+ is the HTTP status (or +nil+).
        class Failure < Error
          # The HTTP status of the answer, or +nil+.
          attr_reader :status

          # [message] what went wrong
          # [status]  the HTTP status, or +nil+
          def initialize(message, status: nil)
            super(message)
            @status = status
          end
        end

        # How long a call may take to connect, in seconds.
        OPEN_TIMEOUT = 15

        # How long a call may wait for the answer, in seconds.
        READ_TIMEOUT = 300

        # The answer of a call: its HTTP +status+ and its JSON +body+ (a Hash).
        Answer = ::Data.define(:status, :body)

        # [feed] the WarpEngine::Feeds::Indie2go whose +base_url+ and +api_key+ it uses
        def initialize(feed)
          @feed = feed
        end

        # Sends the metadata +body+ (a Hash) to <tt>POST /warp-engine/metadata</tt>.
        # Returns the Answer. Raises Failure.
        def metadata(body)
          post("/warp-engine/metadata", {}, JSON.generate(body), "application/json",
               ids: { external_id: body["external_id"], transaction_id: body["transaction_id"], version: body.dig("release", "version") })
        end

        # Sends the image file +path+ of +content_type+ to <tt>POST /warp-engine/image</tt>
        # with the query +params+ (+external_id+, +kind+, +position+,
        # +transaction_id+). Returns the Answer. Raises Failure.
        def image(params, path, content_type)
          post("/warp-engine/image", params, File.binread(path), content_type)
        end

        # Sends the ZIP file +path+ to <tt>POST /warp-engine/artifact</tt> with
        # the query +params+ (+external_id+, +version+, +transaction_id+), streamed,
        # with its SHA-256 in the +X-Content-SHA256+ header. Returns the Answer.
        # Raises Failure.
        def artifact(params, path)
          headers = { "X-Content-SHA256" => Digest::SHA256.file(path).hexdigest }
          File.open(path, "rb") { |file| post("/warp-engine/artifact", params, file, "application/zip", size: File.size(path), headers: headers) }
        end

        private

        def post(path, params, body, content_type, size: nil, ids: {}, headers: {})
          started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
          response = nil
          uri = URI("#{@feed.base_url}#{path}")
          uri.query = URI.encode_www_form(params) if params.any?
          request = Net::HTTP::Post.new(uri)
          request["Authorization"] = "Bearer #{@feed.api_key}"
          request["Content-Type"] = content_type
          request["Accept"] = "application/json"
          headers.each { |name, value| request[name] = value }
          attach(request, body, size)
          response = http(uri).request(request)
          answer(response, path)
        rescue StandardError => e
          failure = e
          raise
        ensure
          log_call(path, params.merge(ids), content_type, size || body.try(:bytesize), started, response, failure)
        end

        def log_call(path, params, content_type, bytes, started, response, failure)
          body = response && parse(response.body)
          FeedLog.write(Indie2go.type_name, "call", feed: @feed.key, endpoint: path, external_id: params[:external_id], transaction_id: params[:transaction_id],
                                        version: params[:version], kind: params[:kind], position: params[:position],
                                        content_type: content_type, bytes: bytes, status: response&.code&.to_i, ok: failure.nil?,
                                        error: body&.dig("error") || (failure && !failure.is_a?(Failure) ? "#{failure.class}: #{failure.message}" : nil),
                                        field: body&.dig("field"), remote_id: body&.dig("id")&.to_s,
                                        ms: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round,
                                        answer: failure ? FeedLog.excerpt(response&.body) : nil)
        end

        def attach(request, body, size)
          if body.respond_to?(:read)
            request.body_stream = body
            request["Content-Length"] = size.to_s
          else
            request.body = body
          end
        end

        def http(uri)
          Net::HTTP.new(uri.host, uri.port).tap do |http|
            http.use_ssl = uri.scheme == "https"
            http.open_timeout = OPEN_TIMEOUT
            http.read_timeout = READ_TIMEOUT
          end
        end

        def answer(response, path)
          status = response.code.to_i
          body = parse(response.body)
          return Answer.new(status: status, body: body) if status.between?(200, 299) && body.fetch("ok", true) != false

          raise Failure.new("#{path}: #{body['error'].presence || "HTTP #{status}"}#{" (#{body['field']})" if body['field']}", status: status)
        end

        def parse(text)
          parsed = text.to_s.empty? ? {} : JSON.parse(text)
          parsed.is_a?(Hash) ? parsed : {}
        rescue JSON::ParserError
          {}
        end
      end
    end
  end
end
