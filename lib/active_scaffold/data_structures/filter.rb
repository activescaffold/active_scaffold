# frozen_string_literal: true

module ActiveScaffold::DataStructures
  class Filter
    include Enumerable

    attr_reader :name, :default_option
    attr_writer :label, :description
    attr_accessor :type, :weight, :css_class, :security_method
    # Dynamic options: a helper name or a proc evaluated in the view.
    # Conditions receive the selected value in the controller.
    attr_accessor :options, :conditions

    def initialize(name, type)
      raise ArgumentError, 'Filter name must use only word characters (a-zA-Z0-9_)' unless name.match?(/\A\w+\z/)

      @label = @name = name.to_sym
      @type = type
      @static_options = []
      @weight = 0
    end

    # adds a FilterOption, creating one from the arguments if need be
    def add(name, options = {})
      if name.is_a?(ActiveScaffold::DataStructures::FilterOption)
        option = name
        name = option.name
      end
      existing = self[name]
      raise ArgumentError, "there is a filter option with '#{name}' name" if existing

      option ||= ActiveScaffold::DataStructures::FilterOption.new(@name, name, options)
      @default_option ||= option.name
      @static_options << option
      self
    end
    alias << add

    def default_option=(name)
      option = self[name]
      raise ArgumentError, "'#{name}' option not found" unless option || dynamic?

      @default_option = option ? option.name : name.to_s.to_sym
    end

    def dynamic?
      @options.present?
    end

    # finds a FilterOption by matching the name
    def [](option_name)
      @static_options.find { |option| option.name.to_s == option_name.to_s }
    end

    def delete(option_name)
      @static_options.delete self[option_name]
    end

    # iterates over the links, possibly by type
    def each(&)
      @static_options.each(&)
    end

    delegate :empty?, to: :@static_options

    def label(*)
      case @label
      when Symbol
        ActiveScaffold::Registry.cache(:translations, @label) { as_(@label) }
      else
        @label
      end
    end

    def description
      case @description
      when Symbol
        ActiveScaffold::Registry.cache(:translations, @description) { as_(@description) }
      else
        @description
      end
    end

    def security_method_set?
      @security_method.present?
    end

    protected

    # called during clone or dup. makes the clone/dup deeper.
    def initialize_copy(from)
      @static_options = []
      from.each { |option| @static_options << option.clone }
    end
  end
end
