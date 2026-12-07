require "base64"
require "digest"
require "openssl"
require "time"
require "uri"

module WarpEngine
  module Feeds
    class ActivityPub
      # HTTP Signatures the way the fediverse uses them
      # (draft-cavage-http-signatures-12): requests are signed with RSA-SHA256
      # over <tt>(request-target) host date</tt> and, with a body, +digest+;
      # incoming ones are checked for +rsa-sha256+ and +hs2019+, a matching
      # +Digest+ and a +Date+ within MAX_SKEW.
      module Signature
        # How far the +Date+ of a signed request may be from now.
        MAX_SKEW = 12 * 60

        # The algorithms an incoming signature may name; both mean RSA-SHA256 here.
        ALGORITHMS = %w[rsa-sha256 hs2019].freeze

        # A parsed +Signature+ header: +key_id+, +algorithm+, the signed +headers+
        # (lowercase names) and the raw +signature+ bytes.
        Parsed = ::Data.define(:key_id, :algorithm, :headers, :signature)

        # Raised when a request's signature is missing, malformed or wrong.
        class Invalid < Error; end

        module_function

        # Returns the headers that sign a request: +Date+, +Host+, +Digest+ (with
        # a +body+), +Signature+ and, with a body, +Content-Type+.
        #
        # [method]      the HTTP method, e.g. <tt>"POST"</tt>
        # [url]         the absolute URL of the request
        # [body]        the request body, or +nil+ for none
        # [key_id]      the address of the public key (<tt>actor#main-key</tt>)
        # [private_key] the PEM of the RSA private key
        # [date]        the +Date+ to sign (default now)
        def sign(method:, url:, key_id:, private_key:, body: nil, date: Time.now.utc)
          uri = URI.parse(url)
          headers = { "Host" => uri.port == uri.default_port ? uri.host : "#{uri.host}:#{uri.port}", "Date" => date.httpdate }
          headers["Digest"] = digest(body) if body
          names = [ "(request-target)", "host", "date" ] + (body ? [ "digest" ] : [])
          target = "#{method.to_s.downcase} #{uri.request_uri}"
          text = signing_string(names, target, headers.transform_keys(&:downcase))
          signed = OpenSSL::PKey::RSA.new(private_key).sign(OpenSSL::Digest.new("SHA256"), text)
          headers["Signature"] = %(keyId="#{key_id}",algorithm="rsa-sha256",headers="#{names.join(' ')}",signature="#{Base64.strict_encode64(signed)}")
          headers["Content-Type"] = CONTENT_TYPE if body
          headers
        end

        # Returns the +Digest+ header value of +body+: <tt>SHA-256=</tt> and the base64 hash.
        def digest(body) = "SHA-256=#{Base64.strict_encode64(Digest::SHA256.digest(body.to_s))}"

        # Returns the Parsed +Signature+ header +value+. Raises Invalid when it
        # lacks a key id or a signature, or names an algorithm outside ALGORITHMS.
        def parse(value)
          fields = value.to_s.scan(/(\w+)="([^"]*)"/).to_h
          raise Invalid, "no signature" if fields["keyId"].blank? || fields["signature"].blank?

          algorithm = fields["algorithm"].presence || "hs2019"
          raise Invalid, "unsupported algorithm #{algorithm}" unless ALGORITHMS.include?(algorithm)

          Parsed.new(key_id: fields["keyId"], algorithm: algorithm,
                     headers: (fields["headers"].presence || "date").downcase.split, signature: Base64.decode64(fields["signature"]))
        end

        # Checks the request against the PEM +public_key+: the signature over
        # the signed headers, the +Digest+ of +body+ (required with a body) and
        # the +Date+. Returns +true+. Raises Invalid otherwise.
        #
        # [method]  the HTTP method
        # [path]    the request path with its query
        # [headers] the request headers, lowercase names
        # [body]    the raw body
        # [parsed]  the Parsed +Signature+ header
        # [now]     the time the +Date+ is compared with
        def verify!(method:, path:, headers:, body:, parsed:, public_key:, now: Time.now.utc)
          check_date!(headers["date"], now) if parsed.headers.include?("date")
          check_digest!(headers["digest"], body, required: body.to_s.present?)
          raise Invalid, "the digest is not signed" if body.to_s.present? && !parsed.headers.include?("digest")

          text = signing_string(parsed.headers, "#{method.to_s.downcase} #{path}", headers)
          key = OpenSSL::PKey::RSA.new(public_key)
          raise Invalid, "the signature does not match" unless key.verify(OpenSSL::Digest.new("SHA256"), parsed.signature, text)

          true
        rescue OpenSSL::PKey::PKeyError => e
          raise Invalid, "unreadable key: #{e.message}"
        end

        # Returns the text a signature covers: one <tt>name: value</tt> line per
        # name of +names+, +target+ for <tt>(request-target)</tt>. Raises Invalid
        # when a signed header is missing from +headers+ (lowercase names).
        def signing_string(names, target, headers)
          names.map do |name|
            next "(request-target): #{target}" if name == "(request-target)"
            raise Invalid, "signed header #{name} is missing" if headers[name].nil?

            "#{name}: #{headers[name]}"
          end.join("\n")
        end

        # Raises Invalid when the +Date+ +value+ is missing, unreadable or more
        # than MAX_SKEW from +now+.
        def check_date!(value, now)
          raise Invalid, "no Date header" if value.blank?

          raise Invalid, "the Date is too far from now" if (Time.httpdate(value) - now).abs > MAX_SKEW
        rescue ArgumentError
          raise Invalid, "unreadable Date header"
        end

        # Raises Invalid when the +Digest+ +value+ does not match +body+, or is
        # missing while +required+.
        def check_digest!(value, body, required:)
          if value.blank?
            raise Invalid, "no Digest header" if required

            return
          end
          sha = value.split(",").map(&:strip).find { |part| part.downcase.start_with?("sha-256=") }
          raise Invalid, "no SHA-256 digest" if sha.nil?
          raise Invalid, "the digest does not match the body" unless sha.split("=", 2).last == digest(body).split("=", 2).last
        end
      end
    end
  end
end
