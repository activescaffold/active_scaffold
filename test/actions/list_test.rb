# frozen_string_literal: true

require 'test_helper'

class ListActionTest < ActiveSupport::TestCase
  def test_core_get_row_delegates_to_get_record
    action = core_action.new
    action.expects(:get_record).with({crud_type: :update}).returns(:record)

    assert_equal :record, action.send(:get_row, crud_type: :update)
  end

  def test_process_member_action_checks_security_method_with_record
    action = core_action.new
    record = Object.new
    link = ActiveScaffold::DataStructures::ActionLink.new('custom', security_method: :custom_authorized?)
    prepare_process_action(action, link, id: '1')
    action.define_singleton_method(:get_row) do |security_options|
      raise 'unexpected security options' unless security_options == {crud_type: :update, action: 'custom'}

      @record = record
    end
    action.define_singleton_method(:custom_authorized?) do |authorized_record|
      raise 'unexpected record' unless authorized_record.equal?(record)

      false
    end

    assert_raises ActiveScaffold::ActionNotAllowed do
      action.send(:process_action_link_action) { flunk 'unauthorized action was yielded' }
    end
  end

  def test_process_collection_action_calls_security_method_without_arguments
    action = core_action.new
    link = ActiveScaffold::DataStructures::ActionLink.new('custom', security_method: :custom_authorized?)
    prepare_process_action(action, link)
    action.define_singleton_method(:custom_authorized?) { true }
    yielded = false

    action.send(:process_action_link_action) { yielded = true }

    assert yielded
  end

  def test_process_get_action_loads_record_for_confirmation
    action = core_action.new
    record = Object.new
    action.stubs(:request).returns(stub(get?: true, head?: false))
    action.stubs(:params).returns(ActionController::Parameters.new(id: '7'))
    action.expects(:find_if_allowed).with('7', :read).returns(record)
    action.expects(:respond_to_action).with(:action_confirmation)

    action.send(:process_action_link_action)

    assert_same record, action.instance_variable_get(:@record)
  end

  def test_load_action_link_record_uses_delete_security_for_delete_requests
    action = core_action.new
    action.stubs(:params).returns(ActionController::Parameters.new(id: '7'))
    action.stubs(:request).returns(stub(delete?: true))
    action.stubs(:action_name).returns('archive')
    action.expects(:get_row).with({crud_type: :delete, action: 'archive'})

    action.send(:load_action_link_record, nil)
  end

  def test_process_member_action_handles_get_row_returning_nil
    action = core_action.new
    link = ActiveScaffold::DataStructures::ActionLink.new('custom', security_method: :custom_authorized?)
    prepare_process_action(action, link, id: '1')
    action.stubs(:get_row).with({crud_type: :update, action: 'custom'}).returns(nil)
    action.define_singleton_method(:custom_authorized?) { true }

    action.send(:process_action_link_action) { flunk 'action without a record was yielded' }

    assert_not action.send(:successful?)
    assert action.flash[:error].present?
  end

  def test_process_member_action_does_not_check_security_when_get_row_raises
    [ActiveRecord::RecordNotFound, ActiveScaffold::RecordNotAllowed].each do |error_class|
      action = core_action.new
      link = ActiveScaffold::DataStructures::ActionLink.new('custom', security_method: :custom_authorized?)
      prepare_process_action(action, link, id: '1')
      action.define_singleton_method(:get_row) { |_| raise error_class }
      security_checked = false
      action.define_singleton_method(:custom_authorized?) { |_| security_checked = true }

      assert_raises(error_class) do
        action.send(:process_action_link_action) { flunk 'action without a record was yielded' }
      end
      assert_not security_checked
    end
  end

  def test_get_row_prepares_list_associations_and_counts
    action = list_action.new
    action.expects(:set_includes_for_columns)
    action.expects(:cache_column_counts).with([:record])

    action.send(:get_row)

    assert_equal :record, action.record
  end

  def test_current_page_moves_to_last_page_when_requested_page_is_out_of_range
    action = list_action.new
    last_page = stub(number: 3)
    pager = stub(number_of_pages: 3, infinite?: false, last: last_page)
    action.stubs(:set_includes_for_columns)
    action.stubs(:find_page_options).returns(:options)
    action.stubs(:find_page).with(:options).returns(stub(number: 9, pager: pager))
    user = stub
    user.expects(:page=).with(3)
    action.stubs(:active_scaffold_config).returns(stub(list: stub(user: user)))

    assert_same last_page, action.send(:current_page)
  end

  def test_show_gets_record_without_list_row_preparation
    action = show_action
    action.expects(:set_includes_for_columns).with(:show)
    action.expects(:get_record)
    action.expects(:get_row).never

    action.send(:do_show)
  end

  def test_find_page_options_does_not_paginate_api_format_by_default
    action = list_action_with_config(format: :json)

    assert_not action.send(:find_page_options).key?(:pagination)
  end

  def test_find_page_options_paginates_api_format_when_enabled
    action = list_action_with_config(format: :json, api_pagination: true)

    assert_equal(
      {sorting: :sorting, count_includes: :count_includes, pagination: true, per_page: 25, page: 3},
      action.send(:find_page_options)
    )
  end

  def test_api_response_includes_pagination_totals_in_headers
    action = core_action.new
    pager = stub(infinite?: false, count: 31, number_of_pages: 3)
    action.instance_variable_set(:@page, stub(pager: pager))
    action.stubs(:active_scaffold_config).returns(stub(list: stub(api_pagination: true)))
    response = mock
    response.expects(:set_header).with('X-Total-Count', '31')
    response.expects(:set_header).with('X-Total-Pages', '3')
    action.stubs(:response).returns(response)

    action.send(:set_api_pagination_headers)
  end

  def test_add_auto_select_options_adds_visible_and_primary_key_columns
    action = list_action.new
    first_name = stub(select_columns: {'people.first_name' => nil})
    calculated = stub(select_columns: {'people.last_name' => 'display_name'})
    primary_key = stub(select_columns: {'people.id' => nil})
    columns = {id: primary_key}
    model = stub(primary_key: :id)
    list = stub(auto_select_columns: true)
    action.stubs(:list_columns).returns([first_name, calculated])
    action.stubs(:active_scaffold_config).returns(stub(list: list, columns: columns, model: model))
    options = {}

    action.send(:add_auto_select_options, options)

    assert_equal 'people.first_name', options[:select][0]
    assert_equal 'people.last_name', options[:select][1].left.to_s
    assert_equal 'display_name', options[:select][1].right
    assert_equal 'people.id', options[:select][2]
  end

  def test_do_refresh_list_removes_id_and_reapplies_search
    action = list_action.new
    parameters = ActionController::Parameters.new(id: '7')
    action.stubs(:params).returns(parameters)
    action.define_singleton_method(:do_search) { nil }
    action.stubs(:search_params).returns({})
    action.expects(:store_search_params_into_session)
    action.expects(:do_search)
    action.expects(:do_list)

    action.send(:do_refresh_list)

    assert_not parameters.key?(:id)
  end

  def test_each_record_in_page_yields_page_items
    action = list_action.new
    action.stubs(:page_items).returns(%i[first second])
    yielded = []

    action.send(:each_record_in_page) { |record| yielded << record }

    assert_equal %i[first second], yielded
  end

  def test_page_items_restores_the_requested_page_after_search
    action = list_action.new
    user = Struct.new(:page).new(4)
    config = Struct.new(:list).new(Struct.new(:user).new(user))
    page = stub(items: %i[first second])
    action.stubs(:active_scaffold_config).returns(config)
    action.define_singleton_method(:do_search) { user.page = 1 }
    action.expects(:current_page).returns(page)

    assert_equal %i[first second], action.send(:page_items)
    assert_equal 4, user.page
    assert_same page, action.instance_variable_get(:@page)
  end

  def test_list_respond_to_html_omits_layout_while_loading_embedded
    action = list_action.new
    action.stubs(:loading_embedded?).returns(true)
    action.expects(:render).with(action: 'list', layout: false)

    action.send(:list_respond_to_html)
  end

  def test_apply_filters_tracks_applied_default_and_requested_filters
    filters = filter_set do |set|
      set.add(:visibility) do |filter|
        filter.add(:all, conditions: {visible: [true, false]})
        filter.add(:visible, conditions: {visible: true})
      end
      set.add(:status) { |filter| filter.add(:active, conditions: {active: true}) }
    end
    action = filters_action(filters, visibility: :visible, status: :active)
    query = mock
    filtered_query = mock
    query.expects(:where).with({visible: true}).returns(filtered_query)
    filtered_query.expects(:where).with({active: true}).returns(:result)

    assert_equal :result, action.send(:apply_filters, query)
    states = action.instance_variable_get(:@filter_states)
    assert_equal({option: filters[:visibility][:visible], status: :applied, default: false, requested: true}, states[:visibility])
    assert_equal({option: filters[:status][:active], status: :applied, default: true, requested: true}, states[:status])
  end

  def test_apply_filters_tracks_disallowed_options
    filters = filter_set do |set|
      set.add(:visibility) do |filter|
        filter.add(:all, conditions: {})
        filter.add(:private, conditions: {}, security_method: :private_filter_allowed?)
      end
    end
    action = filters_action(filters, visibility: :private)
    action.stubs(:private_filter_allowed?).returns(false)

    assert_same action.query, action.send(:apply_filters, action.query)
    states = action.instance_variable_get(:@filter_states)
    assert_equal :disallowed, states[:visibility][:status]
    assert_equal filters[:visibility][:private], states[:visibility][:option]
  end

  def test_apply_filters_only_tracks_disallowed_group_when_requested
    filters = filter_set do |set|
      set.add(:visibility) do |filter|
        filter.security_method = :visibility_filter_allowed?
        filter.add(:all, conditions: {})
      end
    end
    action = filters_action(filters)
    action.stubs(:visibility_filter_allowed?).returns(false)

    action.send(:apply_filters, action.query)
    assert_nil action.instance_variable_get(:@filter_states)

    action = filters_action(filters, visibility: :all)
    action.stubs(:visibility_filter_allowed?).returns(false)
    action.send(:apply_filters, action.query)
    assert_equal :disallowed, action.instance_variable_get(:@filter_states)[:visibility][:status]
  end

  def test_dynamic_filter_conditions_proc_receives_the_value_in_controller_context
    filters = filter_set do |set|
      set.add(:company) do |filter|
        filter.options = :company_options
        filter.conditions = ->(value) { conditions_for_company(value) }
      end
    end
    action = filters_action(filters, company: '42')
    action.expects(:conditions_for_company).with('42').returns({company_id: 42})
    action.query.expects(:where).with({company_id: 42}).returns(:filtered)

    assert_equal :filtered, action.send(:apply_filters, action.query)
    state = action.instance_variable_get(:@filter_states)[:company]
    assert_equal :'42', state[:option].name
    assert_equal :applied, state[:status]
    assert_not state[:default]
    assert state[:requested]
  end

  def test_dynamic_filter_method_receives_the_configured_default
    filters = filter_set do |set|
      set.add(:company) do |filter|
        filter.options = :company_filter_options
        filter.conditions = :conditions_for_company
        filter.default_option = 42
      end
    end
    action = filters_action(filters)
    action.expects(:conditions_for_company).with('42').returns({company_id: 42})
    action.query.expects(:where).with({company_id: 42}).returns(:filtered)

    assert_equal :filtered, action.send(:apply_filters, action.query)
    state = action.instance_variable_get(:@filter_states)[:company]
    assert state[:default]
    assert_not state[:requested]
  end

  def test_dynamic_filter_without_a_selection_does_not_apply_conditions
    filters = filter_set do |set|
      set.add(:company) do |filter|
        filter.options = :company_filter_options
        filter.conditions = :conditions_for_company
      end
    end
    action = filters_action(filters)
    action.expects(:conditions_for_company).never

    assert_same action.query, action.send(:apply_filters, action.query)
  end

  def test_dynamic_filter_keeps_static_default_conditions
    filters = filter_set do |set|
      set.add(:company) do |filter|
        filter.add(:all, conditions: {})
        filter.options = :company_filter_options
        filter.conditions = :conditions_for_company
      end
    end
    action = filters_action(filters)
    action.expects(:conditions_for_company).never
    action.query.expects(:where).with({}).returns(:all)

    assert_equal :all, action.send(:apply_filters, action.query)
  end

  def test_disallowed_dynamic_filters_do_not_evaluate_conditions
    filters = filter_set do |set|
      set.add(:company) do |filter|
        filter.options = :company_filter_options
        filter.conditions = :conditions_for_company
        filter.security_method = :company_filter_allowed?
      end
    end
    action = filters_action(filters, company: '42')
    action.expects(:company_filter_allowed?).returns(false)
    action.expects(:conditions_for_company).never

    assert_same action.query, action.send(:apply_filters, action.query)
    assert_equal :disallowed, action.instance_variable_get(:@filter_states)[:company][:status]
  end

  private

  def prepare_process_action(action, link, parameters = {})
    request = stub(get?: false, head?: false, delete?: false)
    action.stubs(:request).returns(request)
    action.stubs(:params).returns(ActionController::Parameters.new(parameters))
    action.stubs(:action_name).returns('custom')
    action.stubs(:active_scaffold_config).returns(stub(action_links: {'custom' => link}))
    action.stubs(:flash).returns({})
    action.stubs(:respond_to_action)
  end

  def core_action
    Class.new do
      class << self
        def before_action(...); end
        def after_action(...); end
        def around_action(...); end
        def rescue_from(...); end
        def helper_method(...); end
      end

      include ActiveScaffold::Actions::Core
    end
  end

  def list_action
    base = Class.new do
      class << self
        def before_action(...); end
        def helper_method(...); end
      end

      attr_reader :record

      def get_row(_crud_type_or_security_options = :read)
        @record = :record
      end
    end

    Class.new(base) do
      include ActiveScaffold::Actions::List
    end
  end

  def filter_set(&)
    ActiveScaffold::DataStructures::Filters.new.tap(&)
  end

  def list_action_with_config(format:, api_pagination: false)
    action = list_action.new
    user = Struct.new(:sorting, :count_includes, :per_page, :page).new(:sorting, :count_includes, 25, 3)
    list = Struct.new(:api_pagination, :pagination, :user, :auto_select_columns).new(api_pagination, true, user, false)
    action.stubs(:params).returns(ActionController::Parameters.new(format: format))
    action.stubs(:active_scaffold_config).returns(Struct.new(:list).new(list))
    action
  end

  def filters_action(filters, parameters = {})
    list_config = Struct.new(:filters, :refresh_with_header).new(filters, false)
    config = Struct.new(:list).new(list_config)
    query = mock
    base = Class.new do
      class << self
        def before_action(...); end
        def helper_method(...); end
      end

      attr_reader :params, :query

      define_method(:initialize) do
        @params = ActionController::Parameters.new(parameters)
        @query = query
      end

      define_method(:active_scaffold_config) { config }
    end

    Class.new(base) { include ActiveScaffold::Actions::List }.new
  end

  def show_action
    model = Struct.new(:primary_key).new(:id)
    config = Struct.new(:model, :actions).new(model, [:list])
    base = Class.new do
      define_singleton_method(:active_scaffold_config) { config }

      class << self
        def before_action(...); end
        def helper_method(...); end
      end

      delegate :active_scaffold_config, to: :class

      def get_record(_crud_type_or_security_options = :read); end
    end

    Class.new(base) do
      include ActiveScaffold::Actions::List
      include ActiveScaffold::Actions::Show
    end.new
  end
end
