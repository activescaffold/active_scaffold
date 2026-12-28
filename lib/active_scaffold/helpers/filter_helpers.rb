# frozen_string_literal: true

module ActiveScaffold
  module Helpers
    # Helpers rendering filters
    module FilterHelpers
      def clear_filters_params
        active_scaffold_config.list.filters.to_h do |filter|
          [filter.name, nil]
        end
      end

      def display_filters(filters)
        return unless filters_enabled?

        content = render_filters filters
        as_element :filters, content if content.present?
      end

      def render_filters(filters)
        safe_join(filters.sort_by(&:weight).filter_map { |filter| display_filter(filter) })
      end

      def display_filter(filter)
        return if filter.security_method && !controller.send(filter.security_method)

        options = filter_options(filter).reject do |option|
          option.security_method_set? && !controller.send(option.security_method)
        end
        send :"display_filter_as_#{filter.type}", filter, options if options.present?
      end

      def filter_options(filter)
        return filter unless filter.dynamic?

        source = filter.options
        values = source.is_a?(Proc) ? instance_exec(&source) : send(source)
        filter.to_a + Array(values).map do |value|
          next value if value.is_a?(ActiveScaffold::DataStructures::FilterOption)

          label, name = value
          ActiveScaffold::DataStructures::FilterOption.new(filter.name, name.to_s, label: label)
        end
      end

      def display_filter_as_links(filter, options)
        content = options.map { |option| display_action_link(option, nil, nil, authorized: true, level: 1) }
        if content.present?
          display_action_link(filter, safe_join(content), nil, level: 0, title: filter.description)
        end
      end

      def display_filter_as_select(filter, options)
        content = options.map do |option|
          content_tag :option, option.label(nil),
                      data: {url: action_link_url(option, nil)},
                      selected: action_link_selected?(option, nil), title: option.description
        end
        return if content.blank?

        select_tag(
          nil,
          safe_join(content),
          class: "action_group #{filter.css_class}",
          title: filter.description || filter.label,
          data: {remote: :url}
        )
      end
    end
  end
end
