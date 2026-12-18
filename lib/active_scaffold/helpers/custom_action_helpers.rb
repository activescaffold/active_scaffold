# frozen_string_literal: true

module ActiveScaffold
  module Helpers
    module CustomActionHelpers
      # Override in an application helper, or set @custom_action_form_options in prepare_<action>.
      def custom_action_form_options
        config = custom_action_config
        options = {
          form_action: config.name, columns: custom_action_columns, method: config.submit_method,
          headline: @headline || config.title || config.link.label(@record),
          body_partial: @body_partial || config.view || 'form'
        }
        options[:html_options] = {data: {confirm: config.confirm(@record&.to_label)}} if config.confirm?
        options.merge(@custom_action_form_options || {})
      end
    end
  end
end
