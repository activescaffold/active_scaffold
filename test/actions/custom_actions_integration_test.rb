# frozen_string_literal: true

require 'test_helper'

class CustomActionsIntegrationTest < ActionDispatch::IntegrationTest
  setup do
    @person = Person.create!(first_name: 'Alice', last_name: 'Example')
  end

  test 'GET renders configured form columns and submission method without running the block' do
    get action_path(:rename)

    assert_response :success
    assert_select '.rename-view.view'
    assert_select 'form.rename[method=post]' do
      assert_select 'input[name=_method][value=patch]'
      assert_select 'input[name=?]', 'record[first_name]'
      assert_select 'input[name=?]', 'record[last_name]', count: 0
      assert_select 'h4', text: 'Rename person'
    end
    assert_select 'form[data-confirm=?]', 'Rename?'
    assert_equal 'Alice', @person.reload.first_name
  end

  test 'preparation hooks override presentation' do
    get action_path(:rename), params: {prepared: true}

    assert_response :success
    assert_select 'h4', text: 'Prepared rename'
  end

  test 'record-dependent columns are prepared on GET and restored after a failed submission' do
    @person.update!(first_name: 'Extended')

    get action_path(:rename)
    assert_response :success
    assert_select 'form.rename input[name=?]', 'record[last_name]'

    patch action_path(:rename), params: {record: {first_name: 'invalid'}}
    assert_response :success
    assert_includes response.body, 'Cannot rename this person'
    assert_select 'form.rename input[name=?]', 'record[last_name]'

    @person.update!(first_name: 'Alice')
    get action_path(:rename)
    assert_select 'form.rename input[name=?]', 'record[last_name]', count: 0
  end

  test 'dynamic form columns retain the custom action column permissions' do
    @person.update!(first_name: 'Extended', last_name: 'Restricted')

    get action_path(:rename)

    assert_response :success
    assert_select 'form.rename input[name=?]', 'record[first_name]'
    assert_select 'form.rename input[name=?]', 'record[last_name]', count: 0
  end

  test 'submissions execute in controller context with explicit record input' do
    patch action_path(:rename), params: {record: {first_name: 'Renamed'}}

    assert_response :redirect
    assert_equal 'Renamed', @person.reload.first_name
  end

  test 'failed HTML submissions render the form and errors' do
    patch action_path(:rename), params: {record: {first_name: 'invalid'}}

    assert_response :success
    assert_select 'form.rename'
    assert_includes response.body, 'Cannot rename this person'
    assert_equal 'Alice', @person.reload.first_name
  end

  test 'XHR form requests render a partial and submissions update the row' do
    get action_path(:rename), xhr: true
    assert_response :success
    assert_select 'form.rename'
    assert_select '.rename-view.view', count: 0

    patch action_path(:rename), params: {record: {first_name: 'XHR rename'}}, xhr: true
    assert_response :success
    assert_includes response.body, 'link.close'
    assert_includes response.body, 'XHR rename'
  end

  test 'failed XHR submissions retain the form and show errors' do
    patch action_path(:rename), params: {record: {first_name: 'invalid'}}, xhr: true

    assert_response :success
    assert_includes response.body, 'Cannot rename this person'
    assert_includes response.body, 'enable_form'
  end

  test 'GET actions execute the block and display the selected columns' do
    get action_path(:summary)

    assert_response :success
    assert_select '.summary-view.view'
    assert_select 'h4', text: 'Summary for Alice'
    assert_select '.last_name-view', text: 'Example'
    assert_select '.first_name-view', count: 0
    assert_select 'form', count: 0
  end

  test 'an action override can supply ActionColumns before super for HTML and API responses' do
    get action_path(:summary), params: {brief: true}
    assert_response :success
    assert_select '.first_name-view', text: 'Alice'
    assert_select '.last_name-view', count: 0

    get "#{action_path(:summary)}.json", params: {brief: true}
    assert_response :success
    assert_equal 'Alice', response.parsed_body['first_name']
    assert_not response.parsed_body.key?('last_name')
  end

  test 'custom views can render display content or a form body' do
    get action_path(:custom_summary)
    assert_response :success
    assert_select '.custom-summary', text: 'Alice'

    get action_path(:custom_form)
    assert_response :success
    assert_select 'form.custom_form .custom-fields input[name=?]', 'record[first_name]'
  end

  test 'an unimplemented write raises on submission' do
    error = assert_raises(RuntimeError) do
      post action_path(:custom_form), params: {record: {first_name: 'Changed'}}
    end

    assert_match(/block or a do_custom_form override/, error.message)
  end

  test 'commands execute directly and GET only renders confirmation' do
    Person.any_instance.expects(:authorized_for?).with({action: :activate_person, crud_type: :update}).twice.returns(true)

    get action_path(:activate)
    assert_response :success
    assert_equal 'Alice', @person.reload.first_name

    post action_path(:activate)
    assert_response :redirect
    assert_equal 'Activated', @person.reload.first_name
  end

  test 'collection forms render and execute without a target record' do
    get '/custom_action_people/rename_all'
    assert_response :success
    assert_select 'form.rename_all input[name=?]', 'record[first_name]'

    post '/custom_action_people/rename_all', params: {record: {first_name: 'Everyone'}}
    assert_response :redirect
    assert_equal 'Everyone', @person.reload.first_name
  end

  test 'a collection command can implement do_activate_all without a block or input' do
    Person.expects(:authorized_for?).with({action: :activate_all, crud_type: :update}).once.returns(true)

    post '/custom_action_people/activate_all'

    assert_response :redirect
    assert_equal 'Activated', @person.reload.first_name
  end

  test 'non-form hooks receive only the member record or no arguments for collections' do
    CustomActionPeopleController.any_instance.expects(:do_summary).with(@person)
    CustomActionPeopleController.any_instance.expects(:do_activate).with(@person)
    CustomActionPeopleController.any_instance.expects(:do_activate_all).with

    get action_path(:summary), params: {record: 'ignored'}
    assert_response :success
    post action_path(:activate), params: {record: 'ignored'}
    assert_response :redirect
    post '/custom_action_people/activate_all', params: {record: 'ignored'}
    assert_response :redirect
  end

  test 'the list disables denied member links and omits denied collection links' do
    Person.any_instance.stubs(:authorized_for?).returns(true)
    Person.any_instance.stubs(:authorized_for?).with(has_entries(action: :activate_person, crud_type: :update, reason: true))
      .returns([false, 'Activation denied'])
    Person.stubs(:authorized_for?).returns(true)
    Person.stubs(:authorized_for?).with(has_entries(action: :activate_all, crud_type: :update, reason: true))
      .returns([false, 'Bulk activation denied'])

    get '/custom_action_people'

    assert_response :success
    assert_select 'a.activate.disabled[title=?]', 'Activation denied'
    assert_select 'a.activate_all', count: 0
    assert_select 'a.rename_all'
  end

  test 'dynamic collection menus omit denied links' do
    Person.stubs(:authorized_for?).returns(true)
    Person.stubs(:authorized_for?).with(has_entry(:action, :activate_all)).returns([false, 'Bulk activation denied'])

    get '/custom_action_people.js', params: {action_links: 'collection'}, xhr: true

    assert_response :success
    assert_includes response.body, 'rename_all'
    assert_not_includes response.body, 'activate_all'
  end

  test 'a collection submenu ignores a stray record id and keeps menu parameters out of its links' do
    get '/custom_action_people.js', params: {action_links: 'collection.tools', id: @person.id}, xhr: true

    assert_response :success
    assert_includes response.body, 'Refresh list'
    assert_not_includes response.body, 'Restricted command'
    assert_not_includes response.body, 'action_links='
    assert_not_includes response.body, "id=#{@person.id}"
  end

  test 'a conventional security hook can deny an authorized collection action' do
    CustomActionPeopleController.any_instance.expects(:activate_all_authorized?).returns(false)

    post '/custom_action_people/activate_all'

    assert_response :forbidden
    assert_equal 'Alice', @person.reload.first_name
  end

  test 'enforces member and collection permissions on direct requests' do
    Person.any_instance.stubs(:authorized_for?).returns(false)
    get action_path(:rename)
    assert_response :forbidden
    patch action_path(:rename), params: {record: {first_name: 'Forbidden'}}
    assert_response :forbidden
    Person.stubs(:authorized_for?).returns(false)
    post '/custom_action_people/activate_all'
    assert_response :forbidden
    assert_equal 'Alice', @person.reload.first_name
  end

  test 'uses the configured permission name' do
    Person.any_instance.expects(:authorized_for?).with({action: :activate_person, crud_type: :update}).returns(false)

    post action_path(:activate)

    assert_response :forbidden
    assert_equal 'Alice', @person.reload.first_name
  end

  test 'enforces configured action link security for GET and submission' do
    get action_path(:guarded)
    assert_response :forbidden
    post action_path(:guarded)
    assert_response :forbidden
    assert_equal 'Alice', @person.reload.first_name
  end

  test 'rejects unexpected methods and missing form input' do
    post action_path(:rename), params: {record: {first_name: 'Wrong verb'}}
    assert_response :method_not_allowed
    patch action_path(:rename)
    assert_response :bad_request
    post action_path(:summary)
    assert_response :method_not_allowed
    assert_equal 'Alice', @person.reload.first_name
  end

  test 'requires member ids and refuses collection ids' do
    post '/custom_action_people/activate'
    assert_response :bad_request
    post '/custom_action_people/activate_all', params: {id: @person.id}
    assert_response :bad_request
  end

  test 'rejects malformed record input before running the block' do
    ['invalid', ['invalid']].each do |input|
      patch action_path(:rename), params: {record: input}
      assert_response :bad_request
    end
    assert_equal 'Alice', @person.reload.first_name
  end

  test 'custom columns share the active scaffold constraints' do
    controller = CustomActionPeopleController.new
    controller.stubs(:active_scaffold_config).returns(CustomActionPeopleController.active_scaffold_config)
    controller.stubs(:active_scaffold_constraints).returns({})
    controller.send(:register_constraints_with_action_columns, [:first_name])

    columns = controller.active_scaffold_config.custom_actions[:rename].columns
    assert_equal [:first_name], columns.constraint_columns
    assert_empty columns.visible_columns
  end

  test 'generated execution hooks can be overridden and call super' do
    controller = CustomActionPeopleController.new
    controller.stubs(:active_scaffold_config).returns(CustomActionPeopleController.active_scaffold_config)
    controller.define_singleton_method(:do_activate) do |record|
      super(record)
      record.update!(last_name: 'Overridden')
    end
    controller.send(:do_activate, @person)

    assert_equal 'Activated', @person.reload.first_name
    assert_equal 'Overridden', @person.last_name
    assert_not_includes CustomActionPeopleController.action_methods, 'do_activate'
    assert_not_includes CustomActionPeopleController.action_methods, 'prepare_activate'
  end

  test 'JSON display responses use custom columns' do
    get "#{action_path(:summary)}.json"

    assert_response :success
    assert_equal 'Example', response.parsed_body['last_name']
    assert_not response.parsed_body.key?('first_name')
  end

  private

  def action_path(action)
    "/custom_action_people/#{@person.id}/#{action}"
  end
end
