module WarpEngine
  module Feeds
    class ActivityPub
      # The rules of a handle, the <tt>name</tt> of <tt>@name@domain</tt>:
      # lowercase letters, digits and underscores, with dots and dashes inside.
      # Shared by WarpEngine::Feeds::ActivityPub::Actor and the services.
      module Handle
        # What a handle looks like.
        PATTERN = /\A[a-z0-9_](?:[a-z0-9_.-]*[a-z0-9_])?\z/

        # The longest handle.
        MAX_LENGTH = 64

        module_function

        # Whether +value+ is a valid handle.
        def valid?(value)
          text = value.to_s
          text.length <= MAX_LENGTH && PATTERN.match?(text)
        end

        # Returns the handle the software name +name+ gives: +name+ downcased,
        # or +nil+ when that is not a valid handle.
        def from_name(name)
          candidate = name.to_s.downcase
          valid?(candidate) ? candidate : nil
        end

        # Whether +value+ is reserved: the instance handle, a
        # Configuration::BUILTIN_RESERVED name or a Configuration#reserved_handles one.
        def reserved?(value)
          config = ActivityPub.config
          reserved = Array(config.reserved_handles) #: Array[String]
          names = Configuration::BUILTIN_RESERVED + reserved.map(&:to_s) + [ config.instance_handle.to_s ]
          names.include?(value.to_s.downcase)
        end

        # Returns the user and domain of the WebFinger resource +resource+
        # (<tt>acct:name@domain</tt>, also without <tt>acct:</tt> and with a
        # leading <tt>@</tt>), downcased, or +nil+ when it is not one.
        def parse_resource(resource)
          text = resource.to_s.strip.delete_prefix("acct:").delete_prefix("@")
          user, domain, rest = text.split("@")
          return nil if user.blank? || domain.blank? || rest

          [ user.downcase, domain.downcase ]
        end
      end
    end
  end
end
