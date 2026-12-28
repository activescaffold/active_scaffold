# frozen_string_literal: true

require 'test_helper'

class FilterHelpersTest < ActionView::TestCase
  include ActiveScaffold::Helpers::FilterHelpers

  def test_dynamic_helper_options_are_wrapped_without_changing_configuration
    filter = ActiveScaffold::DataStructures::Filter.new(:status, :select)
    filter.add(:all, label: 'All')
    filter.options = :available_statuses
    expects(:available_statuses).twice.returns([['Open', 1]], [['Closed', 2]])

    first = filter_options(filter)
    second = filter_options(filter)

    assert_equal %i[all 1], first.map(&:name)
    assert_equal 'Open', first.last.label
    assert_equal({status: '1'}, first.last.parameters)
    assert_equal %i[all 2], second.map(&:name)
    assert_equal [:all], filter.map(&:name)
  end

  def test_dynamic_proc_options_run_in_the_view_and_preserve_option_objects
    filter = ActiveScaffold::DataStructures::Filter.new(:status, :links)
    option = ActiveScaffold::DataStructures::FilterOption.new(:status, :open, security_method: :can_view_open?)
    filter.options = -> { available_statuses }
    expects(:available_statuses).returns([option])
    controller.expects(:can_view_open?).returns(false)
    expects(:display_filter_as_links).never

    assert_nil display_filter(filter)
  end

  def test_dynamic_options_render_through_the_existing_select_renderer
    filter = ActiveScaffold::DataStructures::Filter.new(:status, :select)
    filter.options = -> { [['<Open>', 1]] }
    stubs(:action_link_url).returns('/records?status=1')
    stubs(:action_link_selected?).returns(true)

    option = Nokogiri::HTML.fragment(display_filter(filter)).at_css('select option')

    assert_equal '<Open>', option.text
    assert_equal '/records?status=1', option['data-url']
    assert_equal 'selected', option['selected']
  end

  def test_dynamic_applied_filter_messages_use_the_option_label
    filter = ActiveScaffold::DataStructures::Filter.new(:company, :links)
    filter.options = -> { [['Acme', 42]] }
    selected = ActiveScaffold::DataStructures::FilterOption.new(:company, '42')
    stubs(:active_scaffold_config).returns(stub(list: stub(filters: {company: filter})))
    extend ActiveScaffold::Helpers::HumanConditionHelpers

    assert_equal 'Acme', active_scaffold_human_filter_for(selected)
  end

  def test_display_filter_as_select_renders_urls_selection_and_metadata
    filter = ActiveScaffold::DataStructures::Filter.new(:status, :select)
    filter.label = 'Status'
    filter.description = 'Filter by status'
    filter.css_class = 'status-filter'
    filter.add(:open, label: 'Open', description: 'Open records')
    filter.add(:closed, label: 'Closed')
    stubs(:action_link_url).with(filter[:open], nil).returns('/records?status=open')
    stubs(:action_link_url).with(filter[:closed], nil).returns('/records?status=closed')
    stubs(:action_link_selected?).with(filter[:open], nil).returns(true)
    stubs(:action_link_selected?).with(filter[:closed], nil).returns(false)

    fragment = Nokogiri::HTML.fragment(display_filter(filter))
    select = fragment.at_css('select.action_group.status-filter')
    open_option = select.css('option').find { |option| option.text == 'Open' }
    closed_option = select.css('option').find { |option| option.text == 'Closed' }

    assert_equal 'Filter by status', select['title']
    assert_equal 'url', select['data-remote']
    assert_equal '/records?status=open', open_option['data-url']
    assert_equal 'selected', open_option['selected']
    assert_equal 'Open records', open_option['title']
    assert_equal '/records?status=closed', closed_option['data-url']
  end
end
