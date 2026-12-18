# frozen_string_literal: true

module ActiveScaffold::DataStructures
  # A custom action's execution contract and its corresponding UI link.
  class CustomAction
    attr_reader :core, :name, :submit_method, :columns, :block, :link,
                :permission, :destructive, :title, :description, :view

    delegate :type, :crud_type, :confirm, :confirm?, to: :link

    def initialize(core, name, options, &block)
      @core = core
      @name = name.to_sym
      @block = block
      options = options.dup
      @submit_method = extract_submit_method(options)
      initialize_metadata(options)
      @columns = core.build_action_columns(self, options.delete(:columns)) if options[:columns]
      @link = build_action_link(options)
    end

    def form?
      columns && submit_method != :get
    end

    def security_options
      {action: permission, crud_type: crud_type}
    end

    def user_settings_key
      :"#{core.model_id}_custom_action_#{name}"
    end

    private

    def extract_submit_method(options)
      method = options.delete(:method)
      verb = (options.delete(:submit_method) || method || :get).to_sym
      return verb if %i[get post put patch delete].include?(verb)

      raise ArgumentError, "Unsupported custom action submit_method: #{verb}"
    end

    def initialize_metadata(options)
      unless %i[member collection].include?(options[:type])
        raise ArgumentError, 'Custom actions require type: :member or :collection'
      end

      @permission = options.delete(:permission) || name
      @destructive = options.key?(:destructive) ? options.delete(:destructive) : submit_method != :get
      @title = options.delete(:title)
      @description = options.delete(:description)
      @view = options.delete(:view)
    end

    def build_action_link(options)
      options[:position] = false unless options.key?(:position) || columns
      options[:method] = columns ? :get : submit_method
      options[:crud_type] ||= default_crud_type
      options[:label] ||= title if title
      ActionLink.new(name, options)
    end

    def default_crud_type
      case submit_method
      when :get then :read
      when :delete then :delete
      else :update
      end
    end
  end
end
