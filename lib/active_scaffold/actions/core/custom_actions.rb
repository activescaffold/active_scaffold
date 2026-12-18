# frozen_string_literal: true

module ActiveScaffold::Actions
  module Core
    module CustomActions
      protected

      def custom_action_config(name = action_name)
        active_scaffold_config.custom_actions[name]
      end

      def process_custom_action(name)
        config = custom_action_config(name)
        validate_custom_action_request(config)
        reading = request.get? || request.head?
        @action_link = config.link
        if reading
          send(:"prepare_#{name}")
          if config.submit_method == :get
            send(:"do_#{name}", (@record if config.type == :member), custom_action_input(config))
            respond_to_action(:custom_action)
          else
            response = config.form? || config.view || config.link.position ? :custom_action : :action_confirmation
            respond_to_action(response)
          end
        else
          process_action_link_action(:custom_action_result, config.security_options) do |record|
            # Collection actions receive a new record for form rendering, but no target record when executed.
            send(:"do_#{name}", record, custom_action_input(config))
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

      # Override prepare_<action> and call super to customize a form before it is rendered.
      def prepare_custom_action(name)
        config = custom_action_config(name)
        @record =
          if config.type == :member
            find_if_allowed(params.require(:id), config.security_options)
          else
            new_model
          end
        record = @record if config.type == :member
        raise ActiveScaffold::ActionNotAllowed unless action_link_authorized?(config.link, record)
      end

      def custom_action_input(config)
        input = config.form? ? params.require(:record) : params[:record] || ActionController::Parameters.new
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
        custom_action_config.columns&.visible_columns_names || list_columns_names
      end
    end
  end
end
