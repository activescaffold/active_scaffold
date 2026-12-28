# frozen_string_literal: true

require 'test_helper'
require 'active_scaffold/test_support/javascript'

class JavascriptCustomActionsTest < ActiveScaffold::TestSupport::Javascript::TestCase
  setup do
    Person.delete_all
    @person = Person.create!(first_name: 'Alice', last_name: 'Example')
  end

  teardown do
    Person.delete_all
  end

  test 'custom forms support validation errors and successful resubmission without reloading' do
    visit '/custom_action_people'
    assert_selector '.active-scaffold'
    execute_script 'window.customActionOriginalDocument = document'

    accept_confirm { find('a.rename').click }
    assert_selector 'form.rename'
    within('form.rename') do
      find('[name="record[first_name]"]').set('invalid')
      accept_confirm { find('[type=submit]').click }
    end
    assert_selector '.messages-container', text: 'Cannot rename this person'
    assert_selector 'form.rename'

    within('form.rename') do
      find('[name="record[first_name]"]').set('Renamed')
      accept_confirm { find('[type=submit]').click }
    end
    assert_no_selector 'form.rename'
    assert_selector 'tbody.records .first_name-column', text: 'Renamed'
    assert_equal 'Renamed', @person.reload.first_name
    assert_javascript 'window.customActionOriginalDocument === document'
  end

  test 'GET custom actions open a show view and execute their display block' do
    visit '/custom_action_people'
    find('a.summary').click

    assert_selector 'h4', text: 'Summary for Alice'
    assert_selector '.last_name-view', text: 'Example'
    assert_no_selector 'form.summary'
  end

  test 'custom commands update the list row without opening an adapter' do
    visit '/custom_action_people'
    find('a.activate').click

    assert_selector 'tbody.records .first_name-column', text: 'Activated'
    assert_no_selector '.as_adapter'
    assert_equal 'Activated', @person.reload.first_name
  end

  test 'a dynamically loaded collection menu hides denied actions and refreshes the list' do
    visit '/custom_action_people'
    assert_selector 'tbody.records .first_name-column', text: 'Alice'
    @person.update!(first_name: 'Updated')

    click_link 'Tools'
    within('.dynamic-menu') do
      assert_no_link 'Restricted command', visible: :all
      click_link 'Refresh list'
    end
    assert_selector 'tbody.records .first_name-column', text: 'Updated'
  end
end
