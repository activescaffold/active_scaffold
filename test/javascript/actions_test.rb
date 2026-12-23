# frozen_string_literal: true

require 'test_helper'
require 'active_scaffold/test_support/javascript'

class JavascriptActionsTest < ActiveScaffold::TestSupport::Javascript::TestCase
  setup do
    Task.delete_all
    Category.delete_all
    @original_categories_config = CategoriesController.active_scaffold_config
    @original_categories_config_block = CategoriesController.active_scaffold_config_block
    configure_categories
  end

  teardown do
    assert_no_javascript_errors if @javascript_page_loaded
  ensure
    CategoriesController.instance_variable_set(:@active_scaffold_config, @original_categories_config)
    CategoriesController.instance_variable_set(:@active_scaffold_config_block, @original_categories_config_block)
  end

  test 'destroy executes the JavaScript response and removes the row' do
    category = Category.create!(name: 'Alpha')
    visit_categories

    accept_confirm { find('a.destroy').click }

    assert_no_selector 'tbody.records > tr.record', text: 'Alpha'
    assert_not Category.exists?(category.id)
    assert_same_document
  end

  test 'positionless member action updates its row without inserting an adapter' do
    category = Category.create!(name: 'Alpha')
    visit_categories

    find('a.rename').click

    assert_selector 'tbody.records .name-column', text: 'Renamed category'
    assert_equal 'Renamed category', category.reload.name
    assert_no_selector '.as_adapter'
    assert_same_document
  end

  test 'failed destroy displays the response errors and re-enables its action' do
    category = Category.create!(name: 'Undeletable')
    visit_categories(force_destroy_failure: true)

    accept_confirm { find('a.destroy').click }

    assert_selector '.messages-container', text: 'This category cannot be deleted'
    assert_selector 'tbody.records .name-column', text: 'Undeletable'
    assert_selector 'a.destroy:not(.disabled)'
    assert Category.exists?(category.id)
    assert_same_document
  end

  test 'positionless collection action executes its response and refreshes the list' do
    %w[Alpha Bravo].each { |name| Category.create!(name: name) }
    visit_categories

    find('a.rename_all').click

    assert_names ['Renamed collection', 'Renamed collection']
    assert_equal ['Renamed collection'], Category.distinct.pluck(:name)
    assert_no_selector '.as_adapter'
    assert_same_document
  end

  test 'remote create inserts the saved record and closes the form' do
    visit_categories
    open_create
    within('form.create') do
      find('[name="record[name]"]').set('Created category')
      find('[type=submit]').click
    end

    assert_selector 'tbody.records .name-column', text: 'Created category'
    assert_no_selector 'form.create'
    assert Category.exists?(name: 'Created category')
    assert_same_document
  end

  test 'invalid remote create renders errors and permits resubmission' do
    visit_categories
    open_create
    within('form.create') do
      find('[name="record[name]"]').set('x')
      find('[type=submit]').click
    end

    assert_selector 'form.create', text: 'too short'
    assert_equal 0, Category.count
    within('form.create') do
      find('[name="record[name]"]').set('Corrected category')
      find('[type=submit]').click
    end
    assert_selector 'tbody.records .name-column', text: 'Corrected category'
    assert_no_selector 'form.create'
    assert_same_document
  end

  test 'remote update replaces its row and closes the adapter' do
    category = Category.create!(name: 'Alpha')
    visit_categories
    find('a.edit').click
    within('form.update') do
      find('[name="record[name]"]').set('Updated category')
      find('[type=submit]').click
    end

    assert_selector 'tbody.records .name-column', text: 'Updated category'
    assert_no_selector 'form.update'
    assert_equal 'Updated category', category.reload.name
    assert_same_document
  end

  test 'invalid remote update replaces the form with validation errors' do
    category = Category.create!(name: 'Alpha')
    visit_categories
    find('a.edit').click
    within('form.update') do
      find('[name="record[name]"]').set('x')
      find('[type=submit]').click
    end

    assert_selector 'form.update', text: 'too short'
    assert_equal 'Alpha', category.reload.name
    within('form.update') do
      find('[name="record[name]"]').set('Corrected category')
      find('[type=submit]').click
    end
    assert_selector 'tbody.records .name-column', text: 'Corrected category'
    assert_no_selector 'form.update'
    assert_same_document
  end

  test 'remote sorting changes row order in both directions' do
    %w[Alpha Bravo].each { |name| Category.create!(name: name) }
    visit_categories
    assert_names %w[Alpha Bravo]

    find('th.name-column_heading a.as_sort').click
    assert_names %w[Bravo Alpha]
    find('th.name-column_heading a.as_sort').click
    assert_names %w[Alpha Bravo]
    assert_same_document
  end

  test 'remote pagination replaces the visible records' do
    %w[Alpha Bravo Charlie].each { |name| Category.create!(name: name) }
    visit_categories
    assert_names %w[Alpha Bravo]

    find('a.as_paginate', text: 'Next').click
    assert_names ['Charlie']
    find('a.as_paginate', text: 'Previous').click
    assert_names %w[Alpha Bravo]
    assert_same_document
  end

  test 'list filter refreshes the results and can be cleared' do
    %w[Alpha Bravo].each { |name| Category.create!(name: name) }
    visit_categories

    find('.filters div.action_group').hover
    click_link 'Alpha only'
    assert_names ['Alpha']
    find('.filters div.action_group').hover
    click_link 'All names'
    assert_names %w[Alpha Bravo]
    assert_same_document
  end

  test 'remote search and reset refresh the results' do
    %w[Alpha Bravo].each { |name| Category.create!(name: name) }
    visit_categories
    find('a.show_search').click
    within('form.search') do
      find('[name=search]').set('Bravo')
      find('[type=submit]').click
    end
    assert_names ['Bravo']

    find('a.show_search').click
    within('form.search') { find('a.as_cancel').click }
    assert_names %w[Alpha Bravo]
    find('a.show_search').click
    assert_equal '', find('form.search input[name=search]').value
    assert_same_document
  end

  test 'select list filter sends its selected URL and refreshes the results' do
    %w[Alpha Bravo].each { |name| Category.create!(name: name) }
    visit_categories

    find('select[data-remote="url"]').select('Bravo only')
    assert_names ['Bravo']
    find('select[data-remote="url"]').select('Every name')
    assert_names %w[Alpha Bravo]
    assert_same_document
  end

  test 'create another fetches a new association subform and saves its fields' do
    category = Category.create!(name: 'Alpha')
    visit_categories
    find('a.edit').click
    assert_selector '.tasks-sub-form .sub-form-record', count: 1
    find('.tasks-sub-form a.as_create_another').click

    within('form.update') do
      assert_selector '.tasks-sub-form .sub-form-record', count: 2
      all('.tasks-sub-form input[name$="[name]"]').last.set('New task')
      find('[type=submit]').click
    end
    assert_no_selector 'form.update'
    assert_equal ['New task'], category.tasks.reload.pluck(:name)
    assert_same_document
  end

  test 'add existing fetches an association subform and associates the selected record' do
    category = Category.create!(name: 'Alpha')
    task = Task.create!(name: 'Existing task')
    visit_categories
    find('a.edit').click
    within('form.update') do
      select 'Existing task', from: 'associated_id'
      find('a.as_add_existing').click
      assert_selector 'input[value="Existing task"]'
      find('[type=submit]').click
    end

    assert_no_selector 'form.update'
    assert_equal category.id, task.reload.category_id
    assert_same_document
  end

  test 'cancel refreshes the parent row after changes in a nested scaffold' do
    category = Category.create!(name: 'Alpha')
    visit_categories
    find('td.tasks-column a').click
    assert_selector '.as_adapter .active-scaffold'
    category.tasks.create!(name: 'Added while open')

    within('.as_adapter') { find('a.as_cancel', match: :first).click }

    assert_no_selector '.as_adapter'
    assert_selector 'td.tasks-column', text: 'Added while open'
    assert_same_document
  end

  test 'inline editing saves the field and updates its displayed value' do
    category = Category.create!(name: 'Alpha')
    visit_categories
    find('td.name-column').click
    within('td.name-column') do
      find('input[type=text]').set('Inline updated')
      find('.inplace_save').click
    end

    assert_selector 'td.name-column', text: 'Inline updated'
    assert_no_selector 'td.name-column input'
    assert_equal 'Inline updated', category.reload.name
    assert_same_document
  end

  test 'a cancelled inline save restores the field and allows another edit' do
    category = Category.create!(name: 'Alpha')
    visit_categories
    execute_script <<~JS
      window.inlineEvents = [];
      jQuery(document).on('as:request:before as:request:abort as:request:complete', event => {
        inlineEvents.push(event.type);
        if (event.type === 'as:request:before') event.preventDefault();
      });
    JS

    find('td.name-column').click
    within('td.name-column') do
      find('input[type=text]').set('Cancelled')
      find('.inplace_save').click
    end

    assert_selector 'td.name-column', text: 'Alpha'
    assert_equal %w[as:request:before as:request:abort as:request:complete], evaluate_script('inlineEvents')
    assert_equal 'Alpha', category.reload.name
    find('td.name-column').click
    assert_selector 'td.name-column input[type=text]'
  end

  test 'invalid inline edit displays errors and restores the saved value' do
    category = Category.create!(name: 'Alpha')
    visit_categories
    find('td.name-column').click
    within('td.name-column') do
      find('input[type=text]').set('x')
      find('.inplace_save').click
    end

    assert_selector '.messages-container', text: 'too short'
    assert_selector 'td.name-column', text: 'Alpha'
    assert_no_selector 'td.name-column input'
    assert_equal 'Alpha', category.reload.name
    assert_same_document
  end

  private

  def configure_categories
    # Rebuild the frozen config for this test; teardown restores the shared controller configuration.
    original_config_block = @original_categories_config_block
    CategoriesController.active_scaffold do |conf|
      original_config_block.call(conf)
      conf.sti_children = nil
      conf.columns = %i[name tasks]
      conf.list.columns = %i[name tasks]
      conf.list.per_page = 2
      conf.list.sorting = {name: :asc}
      conf.columns[:name].inplace_edit = true
      conf.columns[:tasks].options[:subform_columns] = [:name]
      conf.create.columns = %i[name tasks]
      conf.update.columns = %i[name tasks]
      conf.search.columns = [:name]
      conf.search.live = false
      conf.action_links.add :rename, label: 'Rename', type: :member, method: :post, position: false
      conf.action_links.add :rename_all, label: 'Rename all', type: :collection, method: :post, position: false
      conf.list.filters.add(:initial) do |filter|
        filter.add :all, label: 'All names', conditions: {}
        filter.add :alpha, label: 'Alpha only', conditions: {name: 'Alpha'}
      end
      conf.list.filters.add(:selected_name) do |filter|
        filter.type = :select
        filter.add :all, label: 'Every name', conditions: {}
        filter.add :bravo, label: 'Bravo only', conditions: {name: 'Bravo'}
      end
    end
  end

  def visit_categories(params = {})
    visit "/categories?#{params.to_query}"
    assert_selector '.active-scaffold'
    assert_selector 'html' do
      evaluate_script('!!(window.ActiveScaffold && window.jQuery && jQuery.rails && !ActiveScaffold.config.deferInitialSetup)')
    end
    assert_ujs_driver
    execute_script <<~JS
      window.activeScaffoldTestErrors = [];
      window.addEventListener('error', function(event) { activeScaffoldTestErrors.push(event.message); });
      window.addEventListener('unhandledrejection', function(event) { activeScaffoldTestErrors.push(String(event.reason)); });
      window.activeScaffoldOriginalDocument = document;
    JS
    @javascript_page_loaded = true
  end

  def open_create
    find('.active-scaffold-header a.new', match: :first).click
    assert_selector 'form.create[data-remote="true"]'
  end

  def assert_same_document
    assert_javascript 'window.activeScaffoldOriginalDocument === document'
  end

  def assert_names(names)
    assert_selector 'tbody.records > tr.record', count: names.size
    names.each_with_index do |name, index|
      assert_selector "tbody.records > tr.record:nth-child(#{index + 1}) .name-column", exact_text: name
    end
    assert_equal names, all('tbody.records .name-column').map(&:text)
  end
end
