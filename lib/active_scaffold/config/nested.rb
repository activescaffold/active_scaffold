# frozen_string_literal: true

module ActiveScaffold::Config
  class Nested < Base
    self.crud_type = :read

    def initialize(core_config)
      super
      @label = :add_existing_model
      @shallow_delete = self.class.shallow_delete
      @ignore_order_from_association = self.class.ignore_order_from_association
      @allowed_scopes = Set.new
    end

    # global level configuration
    # --------------------------
    cattr_accessor :shallow_delete, instance_accessor: false, default: true

    cattr_accessor :ignore_order_from_association, instance_accessor: false

    # instance-level configuration
    # ----------------------------
    attr_accessor :shallow_delete

    attr_accessor :ignore_order_from_association

    # String method names explicitly allowed for nested scope requests.
    # Custom links can register scopes here without displaying a scoped link.
    attr_reader :allowed_scopes

    # Add a nested ActionLink
    def add_link(attribute, options = {})
      column = @core.columns[attribute.to_sym]
      raise ArgumentError, "unknown column #{attribute}" if column.nil?
      raise ArgumentError, "column #{attribute} is not an association" if column.association.nil?

      label =
        if column.association.polymorphic?
          column.label
        else
          column.association.klass.model_name.human(
            count: column.association.singular? ? 1 : 2,
            default: column.association.klass.name.pluralize
          )
        end
      options.reverse_merge! security_method: :nested_authorized?, label: label
      action_group = options.delete(:action_group) || self.action_group
      action_link = @core.link_for_association(column, options)
      @core.action_links.add_to_group(action_link, action_group) unless action_link.nil?
      action_link
    end

    # Add a nested ActionLink to new action
    def add_new_link(attribute, options = {})
      column = @core.columns[attribute.to_sym]
      raise ArgumentError, "unknown column #{attribute}" if column.nil?
      raise ArgumentError, "column #{attribute} is not an association" if column.association.nil?

      model =
        if column.association.polymorphic?
          column.label
        else
          column.association.klass.model_name.human(count: 1)
        end
      options.reverse_merge!(
        security_method: :nested_authorized?,
        label: as_(:add_model, model: model),
        action: 'new',
        refresh_on_close: false,
        parameters: {parent_controller: @core.controller_path}
      )
      action_group = options.delete(:action_group) || self.action_group
      action_link = @core.link_for_association(column, options)
      @core.action_links.add_to_group(action_link, action_group) unless action_link.nil?
      action_link
    end

    def add_scoped_link(named_scope, options = {})
      action_link = @core.link_for_association_as_scope(named_scope.to_sym, options)
      action_group = options.delete(:action_group) || self.action_group
      @core.action_links.add_to_group(action_link, action_group) unless action_link.nil?
    end

    # the label for this Nested action. used for the header.
    attr_writer :label

    undef_method :new_user_settings
  end
end
