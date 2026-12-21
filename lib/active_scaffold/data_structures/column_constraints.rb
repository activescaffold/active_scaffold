# frozen_string_literal: true

module ActiveScaffold::DataStructures
  # Static constraints only. Never run record-dependent validators or option
  # providers while building a form or a shared tool schema.
  class ColumnConstraints
    def initialize(column, action = nil)
      @column = column
      @model = column.active_record_class
      @action = action
      @validators = @model.validators_on(column.name).select { |validator| applicable?(validator.options) }
      @numerical = validators(:numericality)
      @bounds = @numerical + validators(:comparison)
      @ranges = (@numerical + validators(:inclusion)).filter_map do |options|
        range = options[:in] || options[:within]
        range if range.is_a?(Range)
      end
    end

    def integer?
      (@column.column && @column.column_type == :integer) || @numerical.any? { |options| options[:only_integer] }
    end

    def odd?
      @numerical.any? { |options| options[:odd] }
    end

    def even?
      @numerical.any? { |options| options[:even] }
    end

    def scale
      field = @column.column
      field.scale if field.respond_to?(:scale)
    end

    def minimum
      values = numbers(@bounds, :greater_than_or_equal_to, :equal_to)
      (values + numeric_values(@ranges.map(&:begin) << form_option(:min))).max
    end

    def maximum
      values = numbers(@bounds, :less_than_or_equal_to, :equal_to)
      (values + numeric_values(@ranges.reject(&:exclude_end?).map(&:end) << form_option(:max))).min
    end

    def exclusive_minimum
      numbers(@bounds, :greater_than).max
    end

    def exclusive_maximum
      values = numbers(@bounds, :less_than)
      (values + numeric_values(@ranges.select(&:exclude_end?).map(&:end))).min
    end

    def min_length
      lengths = validators(:length).reject { |options| options[:allow_blank] }
      values = numbers(lengths, :minimum, :is)
      values << form_option(:minlength) if form_option(:minlength).is_a?(Integer)
      values << 1 if validators(:presence).any? { |options| !options[:allow_blank] }
      values.max
    end

    def max_length
      values = numbers(validators(:length), :maximum, :is)
      values << form_option(:maxlength) if form_option(:maxlength).is_a?(Integer)
      if @column.column_type == :string && !rails_enum?
        type = @column.type_for_attribute
        values << type.limit if type.respond_to?(:limit) && type.limit
      end
      values.min
    end

    def rails_enum?
      @model.respond_to?(:defined_enums) && @model.defined_enums.key?(@column.name.to_s)
    end

    def enum
      choices = []
      choices << @model.defined_enums.fetch(@column.name.to_s).keys if rails_enum?
      choices << form_values
      validators(:inclusion).each do |options|
        values = options[:in] || options[:within]
        next unless values.is_a?(Array) || values.is_a?(::Set)
        next if options[:allow_blank]

        choices << static_values(values)
      end
      choices.compact.reduce(:&)
    end

    def nullable?
      return false if @column.null? == false
      return false if @column.required?(@action) == true

      @validators.none? { |validator| rejects_nil?(validator) }
    end

    private

    def applicable?(options)
      return false if options[:if] || options[:unless]
      return false if options[:on] && Array(options[:on]).exclude?(@action)
      return false if options[:except_on] && (!@action || Array(options[:except_on]).include?(@action))

      true
    end

    def validators(kind)
      @validators.filter_map { |validator| validator.options if validator.kind == kind }
    end

    def numbers(validators, *keys)
      numeric_values(validators.flat_map { |options| options.values_at(*keys) })
    end

    def numeric_values(values)
      values.grep(Numeric).select(&:finite?)
    end

    def form_option(key)
      @column.form_ui_options&.[](key) || @column.options[key]
    end

    def form_values
      return if @column.association || %i[select radio enum].exclude?(@column.form_ui)

      options = form_option(:options)
      return unless (options.is_a?(Array) || options.is_a?(Hash)) && options.any?

      static_values(options.map { |label, value| value.nil? ? label : value })
    end

    def static_values(values)
      values.map do |value|
        case value
        when Symbol then value.to_s
        when String, Numeric, true, false, nil then value
        else return nil
        end
      end.uniq
    end

    def length_rejects_nil?(options)
      options.key?(:minimum) || options.key?(:is) || options[:allow_nil] == false || options[:allow_blank] == false
    end

    def rejects_nil?(validator)
      options = validator.options
      return false if options[:allow_nil] || options[:allow_blank]

      case validator.kind
      when :presence, :numericality, :comparison then true
      when :length then length_rejects_nil?(options)
      when :inclusion
        values = options[:in] || options[:within]
        (values.is_a?(Array) || values.is_a?(::Set)) && values.exclude?(nil)
      end
    end
  end
end
