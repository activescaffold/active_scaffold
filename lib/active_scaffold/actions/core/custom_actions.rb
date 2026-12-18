# frozen_string_literal: true

module ActiveScaffold::Actions
  module Core
    module CustomActions
      protected

      def custom_action_config(name = action_name)
        active_scaffold_config.custom_actions[name]
      end

      def custom_action_columns
        config = custom_action_config
        @columns ? active_scaffold_config.build_action_columns(config, @columns) : config.columns
      end

      def process_custom_action(name)
        config = custom_action_config(name)
        validate_custom_action_request(config)
        if request.get? || request.head?
          prepare_custom_action_for_read(config)
          send(:"prepare_#{name}")
          if config.submit_method == :get
            invoke_custom_action(config, @record)
            respond_to_action(:custom_action)
          else
            response = config.form? || config.view || config.link.position ? :custom_action : :action_confirmation
            respond_to_action(response)
          end
        else
          process_action_link_action(:custom_action_result, config.security_options) do |record|
            send(:"prepare_#{name}")
            invoke_custom_action(config, record)
          end
        end
      end

      def validate_custom_action_request(config)
        unless request.get? || request.head? || request.request_method_symbol == config.submit_method
          raise ActionController::MethodNotAllowed
        end

        if config.type == :member
          params.require(:id)
        else
          raise ActionController::BadRequest, 'Collection custom actions do not accept an id' if params[:id]
          raise ActiveScaffold::ActionNotAllowed unless authorized_for?(config.security_options)
        end
      end

      def prepare_custom_action_for_read(config)
        @action_link = config.link
        @record =
          if config.type == :member
            find_if_allowed(params[:id], config.security_options)
          else
            new_model
          end
        record = @record if config.type == :member
        raise ActiveScaffold::ActionNotAllowed unless action_link_authorized?(config.link, record)
      end

      def invoke_custom_action(config, record)
        args = []
        args << record if config.type == :member
        args << custom_action_input if config.form?
        send(:"do_#{config.name}", *args)
      end

      def invoke_custom_action_block(name, *)
        config = custom_action_config(name)
        return instance_exec(*, &config.block) if config.block
        return if config.submit_method == :get

        raise "Custom action #{name} requires a block or a do_#{name} override"
      end

      def custom_action_input
        input = params.require(:record)
        raise ActionController::BadRequest, 'Expected record parameters' unless input.is_a?(ActionController::Parameters)

        input
      end

      def custom_action_respond_to_html
        render action: 'custom_action'
      end

      def custom_action_respond_to_js
        render partial: 'custom_action'
      end

      def custom_action_result_respond_to_html
        config = custom_action_config
        if config.form? && !successful?
          @record ||= new_model if config.type == :collection
          custom_action_respond_to_html
        else
          action_update_respond_to_html
        end
      end

      def custom_action_result_respond_to_js
        action_update_respond_to_js
      end

      def custom_action_result_respond_on_iframe
        responds_to_parent { custom_action_result_respond_to_js }
      end

      def custom_action_result_respond_to_json
        response_to_api(:json, custom_action_columns_names)
      end

      def custom_action_result_respond_to_xml
        response_to_api(:xml, custom_action_columns_names)
      end

      alias custom_action_respond_to_json custom_action_result_respond_to_json
      alias custom_action_respond_to_xml custom_action_result_respond_to_xml

      def custom_action_columns_names
        custom_action_columns&.visible_columns_names || list_columns_names
      end
    end
  end
end
