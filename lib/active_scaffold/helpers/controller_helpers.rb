# frozen_string_literal: true

module ActiveScaffold
  module Helpers
    module ControllerHelpers
      def self.included(controller)
        return unless controller.respond_to? :helper_method

        controller.class_eval do
          helper_method :params_for, :conditions_from_params, :render_parent?,
                        :main_path_to_return, :render_parent_options,
                        :render_parent_action, :nested_singular_association?,
                        :main_form_controller, :build_associated,
                        :generate_temporary_id, :generated_id,
                        :active_scaffold_config_for, :tabbed_by_association,
                        :signed_embedded_options, :signed_return_to_options, :signed_url_options,
                        :signed_tab_selection_options
        end
      end

      include ActiveScaffold::Helpers::IdHelpers

      def active_scaffold_config_for(klass)
        config = self.class.active_scaffold_config_for(klass)
        config.user || config.new_user_settings({}, {})
      end

      # Sign only embedded options supplied by application code, before URL generation.
      def signed_embedded_options(options)
        if options.key?('embedded') || (options[:embedded] && options.key?('controller'))
          options = options.symbolize_keys
        end
        return options unless options[:embedded]

        target = options[:controller] ? controller_requested(options[:controller]) : controller_path
        payload = ActiveScaffold::ParameterSigning.embedded_payload(options[:embedded], controller: target)
        options.merge(eid: ActiveScaffold::ParameterSigning.signature(payload, purpose: :embedded))
      end

      def signed_url_options(options)
        return options unless options.is_a?(Hash)

        signed_return_to_options(signed_embedded_options(options))
      end

      # Only sign tab selections constructed by application code, not parameters
      # inherited from the current request through params_for.
      def signed_tab_selection_options(options)
        options = options.symbolize_keys if options.key?('tabbed_by') || options.key?('controller')
        return options unless options[:tabbed_by]

        target = options[:controller] ? controller_requested(options[:controller]) : controller_path
        payload = ActiveScaffold::ParameterSigning.tab_selection_payload(options, controller: target)
        options.merge(tab_signature: ActiveScaffold::ParameterSigning.signature(payload, purpose: :tab_selection))
      end

      # Call after overridable URL-option builders, immediately before generating a URL.
      def signed_return_to_options(options)
        return options unless options.is_a?(Hash)

        options = options.symbolize_keys if options.key?('return_to') || options.key?('return_to_signature')
        if options[:return_to]
          unless options[:return_to].is_a?(String)
            raise ArgumentError, 'return_to must be a URL string'
          end

          options.merge(return_to_signature: ActiveScaffold::ParameterSigning.signature(options[:return_to],
                                                                                        purpose: :return_to))
        elsif options.key?(:return_to_signature)
          options.except(:return_to_signature)
        else
          options
        end
      end

      def verify_return_to_parameter
        return if params[:return_to].nil?

        unless params[:return_to].is_a?(String) &&
               ActiveScaffold::ParameterSigning.valid_signature?(params[:return_to], params[:return_to_signature],
                                                                 purpose: :return_to)
          raise ::ActionController::BadRequest, 'Invalid return_to signature'
        end
      end

      def generate_temporary_id(record = nil, generated_id = nil)
        unless generated_id
          temp_id = (Time.now.to_f * 1_000_000).to_i.to_s
          temp_id.succ! while @temporary_ids&.dig(record.class.name)&.include?(temp_id)
          generated_id = temp_id
        end
        cache_generated_id record, generated_id
        generated_id
      end

      def cache_generated_id(record, generated_id)
        # cache all generated ids for the same class, so generate_temporary_id can check and ensure ids are unique
        ((@temporary_ids ||= {})[record.class.name] ||= []) << generated_id if record && generated_id
      end

      def generated_id(record)
        @temporary_ids[record.class.name]&.last if record && @temporary_ids
      end

      # These params should not propagate:
      # :adapter and :position are one-use rendering arguments.
      # :sort, :sort_direction, and :page are arguments that stored in the session, if store_user_settings is enabled
      # and wow. no we don't want to propagate :record.
      # :commit is a special rails variable for form buttons
      # :_method is a special rails variable to simulate put, patch and delete actions.
      # :dont_close is submit button which avoids closing form.
      # :auto_pagination is used when all records are loaded automatically with multiple request.
      # :iframe is used to simulate ajax forms loading form in iframe.
      # :associated_id used in add_existing
      # :authenticity_token is sent on some ajax requests
      # :_added is sent on checkbox-list with update_columns
      # :_removed is sent on checkbox-list with update_columns
      # :_popstate sent when loading previous page from history, after using history.pushState
      # :_ jQuery param added for GET requests with cache disabled
      BLACKLIST_PARAMS = %i[adapter position sort sort_direction page record commit _method dont_close auto_pagination
                            iframe associated_id authenticity_token _added _removed _popstate _].freeze

      def params_for(options = {})
        verify_return_to_parameter
        active_scaffold_embedded_params if params[:embedded]
        url_options = base_params_for.merge(options.slice(:controller))
        add_user_settings_to_params(url_options)
        url_options.merge!(options)
        url_options.delete(:return_to_signature) unless url_options[:return_to]
        url_options
      end

      def base_params_for
        unless @params_for
          @params_for = {}
          params.except(*BLACKLIST_PARAMS).each do |key, value|
            @params_for[key.to_sym] = copy_param(value)
          end
          # Prefix namespaced controllers with a slash.
          @params_for[:controller] = "/#{@params_for[:controller]}" unless @params_for[:controller]&.first(1) == '/'
          @params_for.delete(:id) if @params_for[:id].nil?
        end
        @params_for
      end

      def add_user_settings_to_params(url_options)
        return if active_scaffold_config.store_user_settings
        return unless controller_requested(url_options[:controller]) == controller_path

        url_options[:search] ||= copy_param search_params if respond_to?(:search_params, true) && search_params.present?
        url_options[:page] ||= params[:page]
        add_sorting_to_params(url_options)
      end

      def add_sorting_to_params(url_options)
        return unless active_scaffold_config.actions.include?(:list) && active_scaffold_config.list.user.user_sorting?

        column, direction = active_scaffold_config.list.user.sorting.first
        url_options[:sort] ||= column.name
        url_options[:sort_direction] ||= direction
      end
      private :base_params_for, :add_user_settings_to_params, :add_sorting_to_params

      def controller_requested(controller)
        controller = controller.to_s
        return controller[1..] if controller.start_with?('/')
        return controller if controller == controller_path

        # Match Rails' use_relative_controller! when the target includes namespace segments.
        path = controller_path.split('/')[0...-(controller.count('/') + 1)]
        (path << controller).join('/')
      end

      def copy_param(value)
        if controller_params? value
          params_hash value
        else
          value.duplicable? ? value.clone : value
        end
      end

      # Parameters to generate url to the main page (override if the ActiveScaffold is used as a component on another
      # controllers page)
      def main_path_to_return
        verify_return_to_parameter
        if params[:return_to]
          params[:return_to]
        else
          exclude_parameters = %i[utf8 associated_id]
          parameters = {}
          if params[:parent_scaffold] && nested_singular_association?
            parameters[:controller] = params[:parent_scaffold]
            exclude_parameters.push nested.param_name, :association, :parent_scaffold
            # parameters[:eid] = params[:parent_scaffold] # not neeeded anymore?
          end
          parameters.merge! nested.to_params if nested?
          if params[:parent_sti]
            parameters[:controller] = params[:parent_sti]
            # parameters[:eid] = nil # not neeeded anymore?
          end
          parameters[:action] = 'index'
          parameters[:id] = nil
          params_for(parameters).except(*exclude_parameters)
        end
      end

      def nested_singular_association?
        nested? && (nested.belongs_to? || nested.has_one?)
      end

      def main_form_controller
        @main_form_controller ||= parent_controller_name.constantize if params[:parent_controller]
      end

      def render_parent?
        nested_singular_association? || params[:parent_sti]
      end

      def render_parent_options
        if nested_singular_association?
          {controller: nested.parent_scaffold.controller_path, action: :index, id: nested.parent_id}
        elsif parent_sti_controller
          options = params_for(controller: parent_sti_controller.controller_path, action: render_parent_action,
                               parent_sti: nil)
          options.merge!(action: :index, id: @record.to_param) if render_parent_action == :row
          options
        end
      end

      def render_parent_action
        return @parent_action unless @parent_action.nil?

        @parent_action = parent_sti_refreshes_list? ? :index : :row
        @parent_action
      end

      def parent_sti_refreshes_list?
        return false unless parent_sti_controller

        config = parent_sti_controller.active_scaffold_config
        action = {'create' => :create, 'update' => :update, 'destroy' => :delete}[action_name]
        action && config.actions.include?(action) && config.public_send(action).refresh_list
      end
      private :parent_sti_refreshes_list?

      def tabbed_by_association(assoc_column, tabbed_by)
        assoc_column.association.klass.reflect_on_association(tabbed_by)
      end

      # build an associated record for association
      def build_associated(association, parent_record)
        record =
          if association.through?
            build_through_associated(association, parent_record)
          else
            build_direct_associated(association, parent_record)
          end
        yield record if block_given?
        record
      end

      def build_through_associated(association, parent_record)
        unless association.through_reflection.collection?
          parent_record = parent_record.send(association.through_reflection.name)
          return build_associated(association.source_reflection, parent_record)
        end

        # build full chain, only check create_associated on initial parent_record
        parent_record = build_associated(association.through_reflection, parent_record)
        build_associated(association.source_reflection, parent_record).tap do |record|
          reverse_association = association.source_reflection.reverse_association
          save_record_to_association(record, reverse_association, parent_record) # set inverse
        end
      end

      def build_direct_associated(association, parent_record)
        if association.collection?
          parent_record.send(association.name).build
        elsif association.belongs_to? || parent_record.new_record? || parent_record.send(association.name).nil?
          # avoid use build_association in has_one when record is saved and had associated record
          # because associated record would be changed in DB
          parent_record.send(:"build_#{association.name}")
        else
          association.klass.new.tap do |record|
            assign_default_attributes record
            save_record_to_association(record, association.reverse_association, parent_record) # set inverse
          end
        end
      end
      private :build_through_associated, :build_direct_associated

      def save_record_to_association(record, association, value, reverse = nil)
        return unless association

        if association.collection?
          record.association(association.name).target << value
        elsif reverse&.belongs_to?
          value.send(:"#{reverse.name}=", record)
        else
          record.send(:"#{association.name}=", value)
        end
      end
    end
  end
end
