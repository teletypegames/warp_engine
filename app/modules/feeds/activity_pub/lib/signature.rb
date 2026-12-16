require "hailing_frequencies/signature"

module WarpEngine
  module Feeds
    class ActivityPub
      # HTTP Signatures the way the fediverse uses them
      # (draft-cavage-http-signatures-12), through
      # HailingFrequencies::Signature: requests are signed with RSA-SHA256
      # over <tt>(request-target) host date</tt> and, with a body, +digest+;
      # incoming ones are checked for +rsa-sha256+ and +hs2019+, a matching
      # +Digest+ and a +Date+ within MAX_SKEW. A failure is raised as this
      # engine's Invalid.
      module Signature
        # How far the +Date+ of a signed request may be from now.
        MAX_SKEW = HailingFrequencies::Signature::MAX_SKEW

        # The algorithms an incoming signature may name; both mean RSA-SHA256 here.
        ALGORITHMS = HailingFrequencies::Signature::ALGORITHMS

        # A parsed +Signature+ header: +key_id+, +algorithm+, the signed +headers+
        # (lowercase names) and the raw +signature+ bytes.
        Parsed = HailingFrequencies::Signature::Parsed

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
          HailingFrequencies::Signature.sign(method: method, url: url, key_id: key_id, private_key: private_key, body: body, date: date)
        end

        # Returns the +Digest+ header value of +body+: <tt>SHA-256=</tt> and the base64 hash.
        def digest(body) = HailingFrequencies::Signature.digest(body)

        # Returns the Parsed +Signature+ header +value+. Raises Invalid when it
        # lacks a key id or a signature, or names an algorithm outside ALGORITHMS.
        def parse(value) = translate { HailingFrequencies::Signature.parse(value) }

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
          translate do
            HailingFrequencies::Signature.verify!(method: method, path: path, headers: headers, body: body, parsed: parsed,
                                                  public_key: public_key, now: now)
          end
        end

        # Returns the text a signature covers: one <tt>name: value</tt> line per
        # name of +names+, +target+ for <tt>(request-target)</tt>. Raises Invalid
        # when a signed header is missing from +headers+ (lowercase names).
        def signing_string(names, target, headers) = translate { HailingFrequencies::Signature.signing_string(names, target, headers) }

        # Raises Invalid when the +Date+ +value+ is missing, unreadable or more
        # than MAX_SKEW from +now+.
        def check_date!(value, now) = translate { HailingFrequencies::Signature.check_date!(value, now) }

        # Raises Invalid when the +Digest+ +value+ does not match +body+, or is
        # missing while +required+.
        def check_digest!(value, body, required:) = translate { HailingFrequencies::Signature.check_digest!(value, body, required: required) }

        # Runs the block and returns its value, raising a
        # HailingFrequencies::Signature::Invalid as Invalid with its message.
        def translate
          yield
        rescue HailingFrequencies::Signature::Invalid => e
          raise Invalid, e.message
        end
      end
    end
  end
end
