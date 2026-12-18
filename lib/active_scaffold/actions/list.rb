# frozen_string_literal: true

module ActiveScaffold::Actions
  module List
    def self.included(base)
      base.before_action :list_authorized_filter, only: :index
      base.helper_method :list_columns, :count_on_association_class?, :filters_enabled?
    end

    def index
      if params[:action_links] && request.xhr?
        action_links_menu
      elsif params[:id] && !params[:id].is_a?(Array) && request.xhr?
        row
      else
        list
      end
    end

    protected

    def action_links_menu
      path = params.delete(:action_links).split('.')
      @action_links = path.reduce(active_scaffold_config.action_links) do |links, submenu|
        links.subgroup(submenu)
      end
      if @action_links.default_type == :collection
        params.delete(:id)
      elsif params[:id]
        @record = find_if_allowed(params[:id], :read)
      end
      respond_to_action(:action_links_menu, action_links_menu_formats)
    end

    def action_links_menu_formats
      %i[js]
    end

    # get just a single row
    def row
      get_row
      respond_to_action(:row)
    end

    def list
      if %w[index list].include? action_name
        do_list
      else
        do_refresh_list
      end
      respond_to_action(:list)
    end

    def list_respond_to_html
      if loading_embedded?
        render action: 'list', layout: false
      else
        render action: 'list'
      end
    end

    def list_respond_to_js
      if params[:adapter] || loading_embedded?
        render partial: 'list_with_header'
      else
        @auto_pagination = params[:auto_pagination]
        @popstate = params.delete(:_popstate)
        render partial: 'refresh_list', formats: [:js]
      end
    end

    def list_respond_to_xml
      response_to_api(:xml, list_columns_names)
    end

    def list_respond_to_json
      response_to_api(:json, list_columns_names)
    end

    def row_respond_to_html
      render partial: 'row', locals: {record: @record}
    end

    def row_respond_to_js
      render action: 'row'
    end

    def action_links_menu_respond_to_js
      render action: 'action_links_menu'
    end

    # The actual algorithm to prepare for the list view
    def set_includes_for_columns(action = :list, sorting = active_scaffold_config.list.user.sorting)
      @cache_associations = true
      columns = columns_for_action(action)
      joins_cols = columns.select do |col|
        col.sort_joins.present? && includes_need_join?(col, sorting) && !grouped_search?
      end
      active_scaffold_references.concat joins_cols.map(&:sort_joins).flatten.uniq
      active_scaffold_preload.concat columns.filter_map { |c| c.includes.presence }.flatten.uniq
      set_includes_for_sorting(columns, sorting) if sorting.sorts_by_sql?
    end

    def columns_for_action(action)
      if respond_to?(:"#{action}_columns", true)
        send(:"#{action}_columns")
      else
        active_scaffold_config.send(action).columns.visible_columns(flatten: true)
      end
    end

    def set_includes_for_sorting(columns, sorting)
      sorting.each_column do |col|
        next if sorting.constraint_columns.include? col.name
        next unless col.includes.present? && columns.exclude?(col)

        if active_scaffold_config.model.connection.needs_order_expressions_in_select?
          active_scaffold_references << col.includes
        else
          active_scaffold_outer_joins << col.includes
        end
      end
    end

    def includes_need_join?(column, sorting = active_scaffold_config.list.user.sorting)
      (sorting.sorts_by_sql? && sorting.sorts_on?(column)) || scoped_habtm?(column)
    end

    def scoped_habtm?(column)
      assoc = column.association if column.association&.collection?
      assoc&.habtm? && assoc.scope
    end

    def get_row(crud_type_or_security_options = :read)
      set_includes_for_columns
      super
      cache_column_counts [@record]
    end

    def current_page
      set_includes_for_columns

      page = find_page(find_page_options)
      total_pages = page.pager.number_of_pages
      if !page.pager.infinite? && !total_pages.zero? && page.number > total_pages
        page = page.pager.last
        active_scaffold_config.list.user.page = page.number
      end
      page
    end

    # The actual algorithm to prepare for the list view
    def do_list
      # id: nil needed in params_for because rails reuse it even
      # if it was deleted from params (like do_refresh_list does)
      @remove_id_from_list_links = params[:id].blank?
      @page = current_page
      @records = @page.items
      cache_column_counts @records
    end

    def columns_to_cache_counts
      list_columns.select(&:cache_count?)
    end

    def cache_column_counts(records)
      @counts = columns_to_cache_counts.each_with_object({}) do |column, counts|
        if ActiveScaffold::OrmChecks.active_record?(column.association.klass)
          counts[column.name] = count_query_for_column(column, records).count
        elsif ActiveScaffold::OrmChecks.mongoid?(column.association.klass)
          counts[column.name] = mongoid_count_for_column(column, records)
        end
      end
    end

    def count_on_association_class?(column)
      column.association.has_many? && !column.association.through? &&
        (!column.association.as || column.association.reverse_association)
    end

    def count_query_for_column(column, records)
      query =
        if count_on_association_class?(column)
          count_query_on_association_class(column, records)
        else
          count_query_with_join(column, records)
        end
      query.unscope(:order)
    end

    def count_query_on_association_class(column, records)
      key = column.association.primary_key || :id
      query = column.association.klass.where(column.association.foreign_key => records.map(&key.to_sym))
      if column.association.as
        query.where!(column.association.reverse_association.foreign_type => active_scaffold_config.model.name)
      end
      query = query.instance_exec(&column.association.scope) if column.association.scope
      query.group(column.association.foreign_key)
    end

    def count_query_with_join(column, records)
      klass = column.association.klass
      query = active_scaffold_config.model.where(active_scaffold_config.primary_key => records.map(&:id))
                .joins(column.name).group(active_scaffold_config.primary_key)
                .select("#{klass.quoted_table_name}.#{klass.quoted_primary_key}")
      if column.association.scope && klass.instance_exec(&column.association.scope).values[:distinct]
        query = query.distinct
      end
      query
    end

    def mongoid_count_for_column(column, records)
      matches = {column.association.foreign_key => {'$in': records.map(&:id)}}
      if column.association.as
        matches[column.association.reverse_association.foreign_type] = {'$eq': active_scaffold_config.model.name}
      end
      group = {_id: "$#{column.association.foreign_key}", count: {'$sum' => 1}}
      query = column.association.klass.collection.aggregate([{'$match' => matches}, {'$group' => group}])
      query.to_h do |row|
        [row['_id'], row['count']]
      end
    end

    def find_page_options
      options = {
        sorting: active_scaffold_config.list.user.sorting,
        count_includes: active_scaffold_config.list.user.count_includes
      }
      add_pagination_options(options)
      add_auto_select_options(options)
      options
    end

    def add_pagination_options(options)
      options[:pagination] = active_scaffold_config.list.pagination if paginate_list?
      return unless options[:pagination]

      options[:per_page] = active_scaffold_config.list.user.per_page
      options[:page] = active_scaffold_config.list.user.page
    end

    def paginate_list?
      active_scaffold_config.list.api_pagination ||
        (params[:format].nil? ? accepts?(:html, :js) : %w[html js].include?(params[:format]))
    end

    def add_auto_select_options(options)
      return unless active_scaffold_config.list.auto_select_columns

      auto_select_columns = list_columns + [active_scaffold_config.columns[active_scaffold_config.model.primary_key]]
      options[:select] = auto_select_columns.filter_map do |column|
        quoted_select_columns(column.select_columns)
      end.flatten
    end

    def quoted_select_columns(columns)
      columns&.map do |col, name|
        sql_column = active_scaffold_config.columns[col]&.field || col
        name ? Arel.sql(sql_column).as(name) : sql_column
      end
    end

    def do_refresh_list
      params.delete(:id)
      if respond_to? :do_search, true
        store_search_params_into_session if search_params.blank?
        do_search
      end
      do_list
    end

    def each_record_in_page(&)
      page_items.each(&)
    end

    # Iterates in batching order, ignoring the scope's ordering.
    def each_record_in_scope(**, &)
      scoped_query.find_each(**, &)
    end

    def page_items
      @page_items ||= begin
        page_number = active_scaffold_config.list.user.page
        do_search if respond_to? :do_search, true
        active_scaffold_config.list.user.page = page_number
        @page = current_page
        @page.items
      end
    end

    def filtered_query
      apply_filters beginning_of_chain
    end

    def filters_enabled?
      active_scaffold_config.list.filters.present? && params[:id].nil?
    end

    def apply_filters(query)
      return query unless filters_enabled?

      active_scaffold_config.list.refresh_with_header = true

      active_scaffold_config.list.filters.inject(query) do |q, filter|
        default_option = filter[filter.default_option]
        value = params[filter.name] || filter.default_option&.to_s
        filter_option = filter[value]
        filter_option ||= dynamic_filter_option(filter, value) if filter.dynamic? && value
        unless filter_allowed?(filter)
          track_filter filter_option, default_option, :disallowed, filter if params.key?(filter.name)
          next q
        end

        apply_filter q, filter_option, default_option, filter
      end
    end

    def filter_allowed?(filter)
      !filter.security_method_set? || send(filter.security_method)
    end

    def dynamic_filter_option(filter, value)
      ActiveScaffold::DataStructures::FilterOption.new(
        filter.name, value,
        conditions: ->(query) { query.where(dynamic_filter_conditions(filter, value)) }
      )
    end

    def dynamic_filter_conditions(filter, value)
      raise ArgumentError, "Dynamic filter '#{filter.name}' requires conditions" unless filter.conditions

      if filter.conditions.is_a?(Proc)
        instance_exec(value, &filter.conditions)
      else
        send(filter.conditions, value)
      end
    end

    def apply_filter(query, filter_option, default_option, filter = nil)
      if filter_option.nil? || !filter_allowed?(filter_option)
        track_filter filter_option, default_option, filter_option ? :disallowed : :unknown, filter
        return query
      end

      track_filter filter_option, default_option, :applied, filter
      case filter_option.conditions
      when Proc then instance_exec query, &filter_option.conditions
      else query.where(filter_option.conditions)
      end
    end

    def track_filter(filter_option, default_option, status, filter = nil)
      filter_name = filter ? filter.name : default_option.filter_name
      @filter_states ||= {}
      @filter_states[filter_name] = {
        option: filter_option,
        status: status,
        default: filter ? filter_option&.name == filter.default_option : filter_option == default_option,
        requested: params.key?(filter_name)
      }
    end

    def scoped_query
      @scoped_query ||= begin
        do_search if respond_to? :do_search, true
        set_includes_for_columns
        # where(nil) is needed because we need a relation
        append_to_query(filtered_query.where(nil), finder_options)
      end
    end

    # The default security delegates to ActiveRecordPermissions.
    # You may override the method to customize.
    def list_authorized?
      authorized_for?(crud_type: :read)
    end

    def action_update_respond_to_js
      do_refresh_list if @record.blank?
      super
    end

    def objects_for_etag
      objects =
        if @list_columns
          if active_scaffold_config.list.calculate_etag
            @records.to_a
          elsif active_scaffold_config.list.user.sorting
            {etag: active_scaffold_config.list.user.sorting.clause}
          end
        end
      objects.presence || super
    end

    private

    def list_authorized_filter
      raise ActiveScaffold::ActionNotAllowed unless list_authorized?
    end

    def list_formats
      (default_formats + active_scaffold_config.formats + active_scaffold_config.list.formats).uniq
    end
    alias index_formats list_formats

    def row_formats
      (%i[html js] + active_scaffold_config.formats + active_scaffold_config.list.formats).uniq
    end

    def action_update_formats
      (default_formats + active_scaffold_config.formats).uniq
    end

    def action_confirmation_formats
      (default_formats + active_scaffold_config.formats).uniq
    end

    def list_columns
      @list_columns ||= active_scaffold_config.list.columns.visible_columns
    end

    def list_columns_names
      list_columns.collect(&:name)
    end
  end
end
