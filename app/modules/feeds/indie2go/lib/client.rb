require "net/http"
require "json"
require "digest"

module WarpEngine
  module Feeds
    class Indie2go
      # The HTTP side of the partner API: the calls of one send, with the
      # feed's API key as a bearer token and no +Origin+ header.
      #
      #   client = Client.new(feed)
      #   client.metadata(body)                           # POST /warp-engine/metadata
      #   client.image(params, path, "image/png")         # POST /warp-engine/image
      #   client.upload(entry, zip_path, transaction_id)  # POST to the target's upload address
      class Client
        # Raised when the partner answers a call with anything but a 2xx, or
        # not with JSON; +status+ is the HTTP status (or +nil+), +code+ the
        # partner's error code (or +nil+) and +body+ its answer (a Hash).
        class Failure < Error
          # The HTTP status of the answer, or +nil+.
          attr_reader :status

          # The partner's error code, such as +update_in_review+, or +nil+.
          attr_reader :code

          # The partner's answer, a Hash (empty when there was none).
          attr_reader :body

          # [message] what went wrong
          # [status]  the HTTP status, or +nil+
          # [code]    the partner's error code, or +nil+
          # [body]    the partner's answer
          def initialize(message, status: nil, code: nil, body: {})
            super(message)
            @status = status
            @code = code
            @body = body
          end
        end

        # A ZIP from this size on goes in chunks, in bytes (100 MB).
        CHUNKED_FROM = 100 * 1024 * 1024

        # How many times a chunked upload picks up again after a +bad_offset+.
        OFFSET_RETRIES = 3

        # How long a call may take to connect, in seconds.
        OPEN_TIMEOUT = 15

        # How long a call may wait for the answer, in seconds.
        READ_TIMEOUT = 300

        # The answer of a call: its HTTP +status+ and its JSON +body+ (a Hash).
        class Answer < ::Data.define(:status, :body); end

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

        # Sends the ZIP file +path+ of one target to the upload addresses the
        # metadata call answered for it, +entry+ (a Hash with +target+,
        # +upload_url+ and +chunked_start_url+): in one streamed call with its
        # SHA-256 in the +X-Content-SHA256+ header, or in chunks when it is
        # CHUNKED_FROM or bigger. Returns the Answer of the last call, whose
        # +state+ is +waiting+ (another target is still missing), +in_review+
        # or +published+. Raises Failure.
        def upload(entry, path, transaction_id)
          return upload_chunked(entry, path, transaction_id) if File.size(path) >= CHUNKED_FROM

          url = entry["upload_url"].presence || raise(Failure, "no upload address for #{entry['target']}")
          headers = { "X-Content-SHA256" => Digest::SHA256.file(path).hexdigest }
          File.open(path, "rb") do |file|
            post(url, { transaction_id: transaction_id }, file, "application/zip", size: File.size(path), headers: headers, ids: { target: entry["target"] })
          end
        end

        private

        def upload_chunked(entry, path, transaction_id)
          url = entry["chunked_start_url"].presence || raise(Failure, "no chunked upload address for #{entry['target']}")
          ids = { target: entry["target"] }
          started = post(url, { transaction_id: transaction_id }, "", "application/octet-stream", ids: ids).body
          offset = send_chunks(started, path, transaction_id, ids)
          raise Failure, "#{entry['target']}: the store has #{offset} of #{File.size(path)} bytes" unless offset == File.size(path)

          post(started["finish_url"], { transaction_id: transaction_id }, "", "application/octet-stream", ids: ids)
        end

        def send_chunks(started, path, transaction_id, ids)
          size = File.size(path)
          chunk = started["chunk_size"].to_i
          raise Failure, "the store gave no chunk size" unless chunk.positive?

          offset = started["received"].to_i
          retries = 0
          File.open(path, "rb") do |file|
            while offset < size
              file.seek(offset)
              data = file.read(chunk)
              begin
                post(started["chunk_url"], { offset: offset, transaction_id: transaction_id }, data, "application/octet-stream", ids: ids)
                offset += data.bytesize
              rescue Failure => e
                raise unless e.code == "bad_offset" && e.body.key?("received") && (retries += 1) <= OFFSET_RETRIES

                offset = e.body["received"].to_i
              end
            end
          end
          offset
        end

        def address(url, params)
          uri = URI(url.to_s.start_with?("/") ? "#{@feed.base_url}#{url}" : url.to_s)
          query = URI.decode_www_form(uri.query.to_s) + params.compact.map { |name, value| [ name.to_s, value.to_s ] } #: Array[[String, String]]
          uri.query = query.empty? ? nil : URI.encode_www_form(query)
          uri
        end

        def post(url, params, body, content_type, size: nil, ids: {}, headers: {})
          started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
          response = nil
          uri = address(url, params)
          path = uri.path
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
          log_call(path, params.merge(ids), content_type, size || body.try(:bytesize), started, response, failure) # steep:ignore FallbackAny
        end

        def log_call(path, params, content_type, bytes, started, response, failure)
          body = response && parse(response.body)
          FeedLog.write(Indie2go.type_name, "call", feed: @feed.key, endpoint: path, external_id: params[:external_id], transaction_id: params[:transaction_id],
                                        version: params[:version], kind: params[:kind], position: params[:position],
                                        target: params[:target], offset: params[:offset], state: body&.dig("state"),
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
            text = body #: String
            request.body = text
          end
        end

        def http(uri)
          host = uri.host #: String
          Net::HTTP.new(host, uri.port).tap do |http|
            http.use_ssl = uri.scheme == "https"
            http.open_timeout = OPEN_TIMEOUT
            http.read_timeout = READ_TIMEOUT
          end
        end

        def answer(response, path)
          status = response.code.to_i
          body = parse(response.body)
          return Answer.new(status: status, body: body) if status.between?(200, 299) && body.fetch("ok", true) != false

          raise Failure.new("#{path}: #{body['error'].presence || "HTTP #{status}"}#{" (#{body['field']})" if body['field']}",
                            status: status, code: body["error"].presence, body: body)
        end

        def parse(text)
          return {} if text.to_s.empty?

          parsed = JSON.parse(text.to_s)
          parsed.is_a?(Hash) ? parsed : {}
        rescue JSON::ParserError
          {}
        end
      end
    end
  end
end
