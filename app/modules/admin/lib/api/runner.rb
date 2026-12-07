module WarpEngine
  module Admin
    module Api
      # Runs one Operation for a Principal: checks access (.gate), coerces the params
      # to their schema types, calls the handler and maps failures to Error.
      class Runner
        # The strings read as +true+ for a boolean param.
        TRUE_VALUES  = %w[true 1 yes on].freeze
        # The strings read as +false+ for a boolean param.
        FALSE_VALUES = %w[false 0 no off].freeze

        # Runs +operation+ as +principal+ with +params+ and returns its Result.
        #
        # [base_url] the base URL of the request
        # [via]      <tt>:http</tt> or <tt>:mcp</tt>
        #
        # Writes are published as a <tt>warp_engine.admin_api.write</tt>
        # ActiveSupport notification. Raises Error: record not found and missing files
        # become 404, invalid records 422, duplicates and non-empty directories 409,
        # WarpEngine::Ci::Error 502 and ArgumentError 400.
        def self.call(operation, principal:, params:, base_url: nil, via: :http)
          new(operation, principal: principal, params: params, base_url: base_url, via: via).call
        end

        # Prepares a run; see .call.
        def initialize(operation, principal:, params:, base_url:, via:)
          @operation = operation
          @principal = principal
          @raw       = params.to_h.deep_stringify_keys
          @base_url  = base_url
          @via       = via
        end

        # Runs the operation; see .call.
        def call
          gate!
          context = WarpEngine::Admin::Api::Context.new(operation: @operation, principal: @principal, params: coerced_params,
                                base_url: @base_url, via: @via)
          result = @operation.handler.call(context)
          instrument(result) unless @operation.read?
          result
        rescue WarpEngine::Admin::Api::Error
          raise
        rescue ActiveRecord::RecordNotFound, Errno::ENOENT
          raise WarpEngine::Admin::Api::Error.not_found
        rescue ActiveRecord::RecordInvalid => e
          raise WarpEngine::Admin::Api::Error.invalid(e.record)
        rescue ActiveRecord::InvalidForeignKey
          raise WarpEngine::Admin::Api::Error.new(422, "Validation failed", details: { base: [ "refers to a record that does not exist" ] })
        rescue ActiveRecord::RecordNotUnique, Errno::EEXIST
          raise WarpEngine::Admin::Api::Error.conflict("Already exists")
        rescue Errno::ENOTEMPTY
          raise WarpEngine::Admin::Api::Error.conflict("Directory not empty")
        rescue WarpEngine::Ci::Error => e
          raise WarpEngine::Admin::Api::Error.new(502, "CI: #{e.message}")
        rescue ArgumentError => e
          raise WarpEngine::Admin::Api::Error.bad_request(e.message)
        end

        # Raises the Error that stops +principal+ from running +operation+: 404 when the
        # Admin API or the resource is off, 401 without a principal, the resource's own
        # answer while unavailable, 405 for a write when read-only, 403 without the
        # needed scope. Returns +nil+ when allowed.
        def self.gate(operation, principal)
          config = WarpEngine::Admin::Api.config
          resource = operation.resource

          raise WarpEngine::Admin::Api::Error.not_found unless config.enabled?
          raise WarpEngine::Admin::Api::Error.not_found unless resource.always? || config.resource_enabled?(resource.name)
          raise WarpEngine::Admin::Api::Error.unauthorized if principal.nil?
          raise WarpEngine::Admin::Api::Error.new(resource.unavailable[:status], resource.unavailable[:message]) unless resource.available?
          raise WarpEngine::Admin::Api::Error.read_only if config.read_only? && !operation.read?

          scope = operation.required_scope
          raise WarpEngine::Admin::Api::Error.forbidden("This needs the #{scope} scope") unless scope == :any || principal.scope?(scope)
        end

        # Whether .gate lets +principal+ run +operation+.
        def self.permitted?(operation, principal)
          gate(operation, principal)
          true
        rescue WarpEngine::Admin::Api::Error
          false
        end

        private

        def gate!
          self.class.gate(@operation, @principal)
        end

        def coerced_params
          @operation.inputs.each_with_object({}) do |(key, schema), params|
            next unless @raw.key?(key)

            params[key] = coerce(key, @raw[key], schema)
          end.tap do |params|
            params["file"] = @raw["file"] if @operation.multipart? && @raw.key?("file")
          end
        end

        def coerce(key, value, schema)
          return value unless value.is_a?(String)

          types = WarpEngine::Admin::Api::Schema.types(schema)
          return nil if value.empty? && types.include?("null")

          if types.include?("integer")
            Integer(value, 10)
          elsif types.include?("boolean")
            boolean(key, value)
          else
            value
          end
        rescue ArgumentError
          raise WarpEngine::Admin::Api::Error.bad_request("#{key} must be an integer")
        end

        def boolean(key, value)
          return true if WarpEngine::Admin::Api::Runner::TRUE_VALUES.include?(value.downcase)
          return false if WarpEngine::Admin::Api::Runner::FALSE_VALUES.include?(value.downcase)

          raise WarpEngine::Admin::Api::Error.bad_request("#{key} must be true or false")
        end

        def instrument(result)
          ActiveSupport::Notifications.instrument(
            "warp_engine.admin_api.write",
            principal: @principal,
            operation: @operation.key,
            resource:  @operation.resource.name,
            action:    @operation.name,
            via:       @via,
            data:      result&.data
          )
        end
      end
    end
  end
end
