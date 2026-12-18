# frozen_string_literal: true

require 'test_helper'

class CustomActionsTest < ActiveSupport::TestCase
  setup do
    @core = config_for(:person)
    @actions = @core.custom_actions
  end

  test 'requires an explicit member or collection type' do
    [nil, :other].each do |type|
      assert_raises(ArgumentError) { @actions.add(:example, type: type) }
    end
    assert_nil @core.action_links[:example]
  end

  test 'defaults to a GET display action without positioning' do
    action = @actions.add(:example, type: :member)

    assert_same action, @actions['example']
    assert_equal [action], @actions.to_a
    assert_same action.link, @core.action_links[:example]
    assert_equal :get, action.submit_method
    assert_equal :get, action.link.method
    assert_equal :read, action.crud_type
    assert_equal :example, action.permission
    assert_not action.destructive
    assert_not action.form?
    assert_equal false, action.link.position
  end

  test 'forms use GET links and retain action link settings and metadata' do
    block = proc { |record, input| record.update(input) }
    action = @actions.add(:example, type: :member, submit_method: :patch, columns: [:first_name],
                                    permission: :rename, title: 'Rename', description: 'Change a name',
                                    view: 'fields', confirm: 'Sure?', weight: 5, &block)

    assert action.form?
    assert action.destructive
    assert_equal :patch, action.submit_method
    assert_equal :get, action.link.method
    assert_equal :replace, action.link.position
    assert_equal :update, action.crud_type
    assert_equal({action: :rename, crud_type: :update}, action.security_options)
    assert_equal [:first_name], action.columns.to_a
    assert_same action, action.columns.action
    assert_equal ['first_name'], action.columns.visible_columns_names.map(&:to_s)
    assert_same block, action.block
    assert_equal 'Rename', action.link.label
    assert_equal 'Change a name', action.description
    assert_equal 'fields', action.view
    assert_equal 'Sure?', action.confirm
    assert_equal 5, action.link.weight
  end

  test 'GET columns are for display' do
    action = @actions.add(:example, type: :member, columns: [:last_name])

    assert_not action.form?
    assert_equal :read, action.columns.action.crud_type
    assert_equal :replace, action.link.position
  end

  test 'method is accepted as an alias and submit_method takes priority' do
    action = @actions.add(:example, type: :member, method: :delete)
    assert_equal :delete, action.submit_method
    assert_equal :delete, action.link.method
    assert_equal :delete, action.crud_type

    action = @actions.add(:another, type: :collection, method: :delete, submit_method: :post)
    assert_equal :post, action.submit_method
    assert_equal :update, action.crud_type
  end

  test 'explicit options override inferred values' do
    action = @actions.add(:example, type: :collection, submit_method: :post, position: :top,
                                    destructive: false, crud_type: :create)
    assert_equal :top, action.link.position
    assert_equal :create, action.crud_type
    assert_not action.destructive
  end

  test 'rejects invalid methods and duplicate definitions' do
    assert_raises(ArgumentError) { @actions.add(:example, type: :member, submit_method: :trace) }
    @actions.add(:example, type: :member)
    assert_raises(ArgumentError) { @actions.add(:example, type: :member) }
    @core.action_links.add(:another)
    assert_raises(ArgumentError) { @actions.add(:another, type: :member) }
  end

  test 'inherited controller configuration rebuilds custom actions independently' do
    parent = CustomActionPeopleController.active_scaffold_config
    child = Class.new(CustomActionPeopleController) { active_scaffold :person }.active_scaffold_config

    assert_not_same parent.custom_actions, child.custom_actions
    assert_not_same parent.custom_actions[:rename], child.custom_actions[:rename]
    assert_not_same parent.custom_actions[:rename].columns, child.custom_actions[:rename].columns
    assert child.custom_actions[:rename].frozen?
  end

  test 'child controllers retain inherited preparation hooks' do
    child = Class.new(CustomActionPeopleController) { active_scaffold :person }
    controller = child.new
    controller.params = ActionController::Parameters.new(id: '1', prepared: true)
    controller.stubs(:active_scaffold_config).returns(child.active_scaffold_config)
    controller.stubs(:find_if_allowed).returns(Person.new(first_name: 'Alice'))

    controller.send(:prepare_rename)

    assert_equal 'Prepared rename', controller.instance_variable_get(:@headline)
  end
end
