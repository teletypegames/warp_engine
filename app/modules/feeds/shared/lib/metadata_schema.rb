module WarpEngine
  module Feeds
    # The metadata a feed type asks for (Base.builtin_metadata_schema): its
    # fields (Field) and how each is mapped from the catalog
    # (Mapping). What a field has no mapping for comes from the feed's own
    # metadata of the software (WarpEngine::Feeds::SoftwareMetadata); an own
    # value also wins over a mapped one. WarpEngine::Feeds::MetadataComposer
    # puts the two together and checks the result against the schema.
    #
    #   MetadataSchema.build(:indie2go) do
    #     field :title, required: true, limit: 60
    #     field :genre, enum: %w[puzzle rpg], required: true
    #     field :controls, array: %w[keyboard mouse touch gamepad], required: true
    #     field :genai, type: :boolean
    #     field :content, required: true do
    #       field :violence, enum: %w[none mild], default: "none"
    #     end
    #     map :title, from: :title
    #     map :genai, from: "tag:content" do |value|
    #       %w[ai_generated ai_assisted].include?(value)
    #     end
    #     map(:catalog_url) { |context| context.catalog_url }
    #   end
    class MetadataSchema
      # The field types.
      TYPES = %w[string text boolean integer enum array object].freeze

      # One field: its +name+, +type+ (one of TYPES), the allowed +values+ of
      # an +enum+ or +array+, the sub-+fields+ of an +object+, whether it is
      # +required+, the name of the boolean field beside it that makes it
      # required when +true+ (+required_if+, or +nil+), its +default+, the
      # longest text (+limit+) and a +label+.
      class Field < ::Data.define(:name, :type, :values, :fields, :required, :required_if, :default, :limit, :label)
        # Returns the field as the Admin API describes it.
        def to_payload
          { name: name, type: type, values: values, required: required, requiredIf: required_if, default: default, limit: limit, label: label,
            fields: fields&.map(&:to_payload) }.compact
        end
      end

      # One mapping: the field +name+, its +source+ (a Software attribute as a
      # Symbol, <tt>"tag:KEY"</tt>, or +nil+) and a +block+ that turns the
      # source's value (or, without a source, the MetadataComposer::Context)
      # into the field's value.
      class Mapping < ::Data.define(:name, :source, :block); end

      # The block of #field for an +object+ and of the schema: collects fields.
      class FieldBuilder
        # The fields declared so far, a list of Field.
        attr_reader :fields

        # Creates an empty builder; +owner+ names it in messages.
        def initialize(owner)
          @owner = owner
          @fields = []
        end

        # Declares the field +name+. The type is +type+, else +enum+ when
        # +enum+ is given, +array+ when +array+ is, +object+ with a block,
        # +string+ otherwise. +required_if+ names a boolean field beside it:
        # the field is required when that one is +true+. Raises ArgumentError
        # for a repeated or malformed name or an unknown type.
        def field(name, type: nil, enum: nil, array: nil, required: false, required_if: nil, default: nil, limit: nil, label: nil, &block)
          name = Catalog::Tags.checked_key(name, "field of #{@owner}")
          raise ArgumentError, "#{@owner} has the field #{name} twice" if @fields.any? { |field| field.name == name }

          type = (type || (enum && :enum) || (array && :array) || (block && :object) || :string).to_s
          raise ArgumentError, "#{@owner}.#{name}: unknown type #{type}" unless TYPES.include?(type)

          fields = nil
          if type == "object"
            builder = FieldBuilder.new("#{@owner}.#{name}")
            builder.instance_eval(&block) if block
            fields = builder.fields.freeze
          end
          values = Array(enum || array).map(&:to_s).freeze if %w[enum array].include?(type)
          @fields << Field.new(name: name, type: type, values: values, fields: fields, required: required == true, required_if: required_if&.to_s,
                               default: default, limit: limit, label: label&.to_s)
        end
      end

      # The block of the schema: fields (FieldBuilder) and mappings.
      class Builder < FieldBuilder
        # The mappings declared so far, a list of Mapping.
        attr_reader :mappings

        # Creates an empty builder for the schema +key+.
        def initialize(key)
          super(key)
          @mappings = []
        end

        # Maps the field +name+ from +from+ (a Software attribute as a Symbol,
        # or <tt>"tag:KEY"</tt>), turned by +block+ when given; without +from+
        # the block gets the MetadataComposer::Context. Raises ArgumentError
        # without either.
        def map(name, from: nil, &block)
          raise ArgumentError, "map #{name}: give from: or a block" if from.nil? && block.nil?

          @mappings << Mapping.new(name: name.to_s, source: from, block: block)
        end
      end

      class << self
        # Returns the schema +key+ built from +block+ (Builder).
        def build(key, &block)
          builder = Builder.new(key.to_s)
          builder.instance_eval(&block) if block
          new(key.to_s, builder.fields.freeze, builder.mappings.freeze)
        end
      end

      # The schema key, its fields (Field) and mappings (Mapping).
      attr_reader :key, :fields, :mappings

      # [key]      the schema key
      # [fields]   the Field list
      # [mappings] the Mapping list
      def initialize(key, fields, mappings)
        @key = key
        @fields = fields
        @mappings = mappings
      end

      # Returns the Field +name+, or +nil+.
      def field(name) = fields.find { |field| field.name == name.to_s }

      # Returns the names of the fields that have a mapping.
      def mapped_names = mappings.map(&:name)

      # Returns the names of the fields the feed's own metadata must hold:
      # the fields without a mapping.
      def own_names = fields.map(&:name) - mapped_names

      # Returns the problems of +data+ (a Hash with String keys) against the
      # fields, as sentences: a missing required field (or one its
      # +required_if+ field makes required), a value out of its list, a text
      # too long, a wrong type. Empty when it fits.
      def problems(data, fields = self.fields, prefix = "")
        data = data.to_h
        fields.flat_map do |field|
          required = field.required || (field.required_if && data[field.required_if] == true)
          field_problems(field, data[field.name], "#{prefix}#{field.name}", required)
        end
      end

      # Returns +data+ with every field read from form input: Strings to
      # booleans and integers, blanks dropped, arrays without blanks, objects
      # recursively. Keys the schema does not have are dropped.
      def coerce(data, fields = self.fields)
        data = data.to_h.stringify_keys
        coerced = {} #: data
        fields.each_with_object(coerced) do |field, result|
          next unless data.key?(field.name)

          value = coerce_value(field, data[field.name])
          result[field.name] = value unless value.nil?
        end
      end

      # Returns the defaults of the fields as a Hash (objects recursively).
      def defaults(fields = self.fields)
        found = {} #: data
        fields.each_with_object(found) do |field, result|
          sub_fields = field.fields #: Array[Field]
          value = field.type == "object" ? defaults(sub_fields) : field.default
          result[field.name] = value unless value.nil? || value == {}
        end
      end

      # Returns the schema as the Admin API describes it.
      def to_payload = { key: key, fields: fields.map(&:to_payload), mapped: mapped_names }

      private

      def field_problems(field, value, path, required)
        return required ? [ "#{path} is missing" ] : [] if blank?(value)

        values = field.values #: Array[String]
        sub_fields = field.fields #: Array[Field]
        case field.type
        when "enum" then values.include?(value.to_s) ? [] : [ "#{path} must be one of #{values.join(', ')}" ]
        when "array" then array_problems(field, value, path)
        when "object" then value.is_a?(Hash) ? problems(value, sub_fields, "#{path}.") : [ "#{path} must be an object" ]
        when "boolean" then [ true, false ].include?(value) ? [] : [ "#{path} must be true or false" ]
        when "integer" then value.is_a?(Integer) ? [] : [ "#{path} must be a whole number" ]
        else field.limit && value.to_s.length > field.limit ? [ "#{path} is longer than #{field.limit}" ] : []
        end
      end

      def array_problems(field, value, path)
        return [ "#{path} must be a list" ] unless value.is_a?(Array)

        values = field.values #: Array[String]
        unknown = value.map(&:to_s) - values
        unknown.any? ? [ "#{path}: #{unknown.join(', ')} not in #{values.join(', ')}" ] : []
      end

      def blank?(value) = value.nil? || (value.respond_to?(:empty?) && value.empty?)

      def coerce_value(field, value)
        list = value #: Object
        sub_fields = field.fields #: Array[Field]
        case field.type
        when "boolean" then value.is_a?(String) ? ActiveModel::Type::Boolean.new.cast(value.presence) : value
        when "integer" then value.is_a?(String) ? (value.strip.empty? ? nil : Integer(value, exception: false)) : value
        when "array" then Array(list).map(&:to_s).reject(&:empty?)
        when "object" then coerce(value, sub_fields)
        else value.is_a?(String) ? value.presence : value
        end
      end
    end
  end
end
