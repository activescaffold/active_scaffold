# frozen_string_literal: true

require 'test_helper'

class RenderFieldScopeTest < ActionDispatch::IntegrationTest
  setup do
    @person = Person.create!(first_name: 'Visible person')
    @car = Car.create!(person: @person, brand: 'Private brand', model: 'Original model')
    ActiveScaffold::DataStructures::Column.any_instance.stubs(:update_columns).returns([:brand])
  end

  test 'scope cannot call arbitrary methods on the parent' do
    Person.any_instance.expects(:touch).never

    render_car('[touch]')

    assert_response :bad_request
  end

  test 'scope cannot destroy or delete an associated record' do
    %w[destroy delete].each do |method|
      render_car("[car][#{method}]")

      assert_response :bad_request
      assert Car.exists?(@car.id)
    end
  end

  test 'scope rejects a final record from a different model' do
    CarsController.any_instance.expects(:update_column_from_params).never

    render_car('[car][person]')

    assert_response :bad_request
    assert_equal 'Original model', @car.reload.model
  end

  test 'singular associations still render without saving changes' do
    render_car('[car]')

    assert_response :success
    assert_includes response.body, 'Private brand'
    assert_equal 'Original model', @car.reload.model
  end

  test 'full form updates still render saved rows' do
    ActiveScaffold::DataStructures::Column.any_instance.stubs(:send_form_on_update_column).returns(true)

    render_car('[car]', record: {car: {id: @car.id, model: 'Changed model'}})

    assert_response :success
    assert_includes response.body, 'Private brand'
    assert_equal 'Original model', @car.reload.model
  end

  test 'collection rows render with and without full form updates' do
    building = Building.create!(owner: @person, name: 'Original building')
    ActiveScaffold::DataStructures::Column.any_instance.stubs(:update_columns).returns([:name])

    [false, true].each do |send_form|
      ActiveScaffold::DataStructures::Column.any_instance.stubs(:send_form_on_update_column).returns(send_form)
      post '/buildings/render_field.js', params: {
        column: 'name', value: 'Changed building', parent_controller: 'people', parent_id: @person.id,
        scope: "[buildings][#{building.id}]", record: {buildings: {building.id.to_s => {id: building.id, name: 'Changed building'}}}
      }, xhr: true

      assert_response :success
      assert_includes response.body, 'Changed building'
      assert_equal 'Original building', building.reload.name
    end
  end

  test 'new collection rows render with and without full form updates' do
    ActiveScaffold::DataStructures::Column.any_instance.stubs(:update_columns).returns([:name])

    [false, true].each do |send_form|
      ActiveScaffold::DataStructures::Column.any_instance.stubs(:send_form_on_update_column).returns(send_form)
      assert_no_difference 'Building.count' do
        post '/buildings/render_field.js', params: {
          column: 'name', value: 'New building', parent_controller: 'people', parent_id: @person.id,
          scope: '[buildings][123456]', record: {buildings: {'123456' => {name: 'New building'}}}
        }, xhr: true
      end

      assert_response :success
      assert_includes response.body, 'New building'
    end
  end

  private

  def render_car(scope, **attributes)
    post '/cars/render_field.js', params: {
      column: 'model', value: 'Changed model', parent_controller: 'people', parent_id: @person.id, scope: scope
    }.merge(attributes), xhr: true
  end
end

class FindFromScopeTest < ActiveSupport::TestCase
  setup do
    @person = Person.create!(first_name: 'Parent')
    @car = Car.create!(person: @person, model: 'Saved car')
    @controller = CarsController.new
    CarsController.any_instance.stubs(:active_scaffold_config).returns(CarsController.active_scaffold_config)
    BuildingsController.any_instance.stubs(:active_scaffold_config).returns(BuildingsController.active_scaffold_config)
    CarsController.any_instance.stubs(:main_form_controller).returns(PeopleController)
    BuildingsController.any_instance.stubs(:main_form_controller).returns(PeopleController)
    CarsController.any_instance.stubs(:params).returns(ActionController::Parameters.new(parent_id: @person.id))
    BuildingsController.any_instance.stubs(:params).returns(ActionController::Parameters.new(parent_id: @person.id))
  end

  test 'collection scopes select only children of the parent' do
    controller = BuildingsController.new
    building = Building.create!(owner: @person, name: 'Owned building')
    other = Building.create!(name: 'Other building')

    assert_equal building, controller.send(:find_from_scope, @person, "[buildings][#{building.id}]")
    assert_nil controller.send(:find_from_scope, @person, "[buildings][#{other.id}]")
  end

  test 'new collection rows can be resolved by their temporary form identifier' do
    controller = BuildingsController.new
    building = Building.new(name: 'Unsaved building')
    controller.instance_variable_set(:@new_records, Building => {'123456' => building})

    assert_same building, controller.send(:find_from_scope, @person, '[buildings][123456]')
    assert_predicate building, :new_record?
  end

  test 'copied collection rows remain supported' do
    controller = BuildingsController.new
    building = Building.create!(owner: @person, name: 'Private building')
    copy = controller.send(:copy_attributes, building)
    @person.association(:buildings).target = [copy]
    @person.association(:buildings).loaded!
    assert_predicate copy, :new_record?
    assert_same copy, controller.send(:find_from_scope, @person, "[buildings][#{building.id}]")
  end

  test 'new singular association records remain supported' do
    car = @person.build_car(model: 'New car')

    assert_same car, @controller.send(:find_from_scope, @person, '[car]')
  end

  test 'missing associations preserve new row fallback' do
    @car.destroy!

    assert_nil @controller.send(:find_from_scope, @person.reload, '[car]')
  end

  test 'associations outside the create action columns are rejected before traversal' do
    @controller.stubs(:params).returns(ActionController::Parameters.new)
    @person.expects(:address).never

    assert_raises(ActionController::BadRequest) do
      @controller.send(:find_from_scope, @person, '[address]')
    end
  end

  test 'associations outside nested subform columns are rejected before traversal' do
    building = Building.create!(owner: @person, name: 'Building')
    Building.any_instance.expects(:tenants).never

    assert_raises(ActionController::BadRequest) do
      @controller.send(:find_from_scope, @person, "[buildings][#{building.id}][tenants][#{@person.id}][car]")
    end
  end

  test 'association column authorization is checked before traversal' do
    @person.stubs(:authorized_for?).returns(true)
    @person.stubs(:authorized_for?).with(action: nil, crud_type: :update, column: :car).returns(false)
    @person.expects(:car).never

    assert_raises(ActionController::BadRequest) do
      @controller.send(:find_from_scope, @person, '[car]')
    end
  end

  test 'nested associations included in subform columns remain supported' do
    config = config_for(Person)
    config.columns[:buildings].options[:subform_columns] = [:owner]
    @controller.stubs(:main_form_controller).returns(stub(active_scaffold_config: config))
    building = Building.create!(owner: @person, name: 'Building')

    assert_equal @car, @controller.send(:find_from_scope, @person, "[buildings][#{building.id}][owner][car]")
  end

  test 'association specific subform columns restrict nested traversal' do
    config = config_for(Person)
    config.columns[:buildings].options[:subform_columns] = [:name]
    parent_controller = stub(active_scaffold_config: config)
    @controller.stubs(:main_form_controller).returns(parent_controller)
    building = Building.create!(owner: @person, name: 'Building')
    Building.any_instance.expects(:owner).never

    assert_raises(ActionController::BadRequest) do
      @controller.send(:find_from_scope, @person, "[buildings][#{building.id}][owner][car]")
    end
  end

  test 'scope helpers remain protected controller methods' do
    %i[main_form_columns find_from_scope column_in_scope record_in_scope].each do |method|
      assert_includes CarsController.protected_instance_methods, method
      assert_not_includes CarsController.action_methods, method.to_s
    end
  end
end
