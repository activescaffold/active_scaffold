# frozen_string_literal: true

require 'test_helper'

class AttributeParamsTest < ActiveSupport::TestCase
  def setup
    @controller = Controller.new
  end

  def test_saving_simple_record
    model = update_record_from_params(Person.new, :create, :first_name, :last_name, first_name: 'First', last_name: '')
    assert_equal 'First', model.first_name
    assert_nil model.last_name
    assert model.buildings.blank?
    assert model.save

    model.buildings.create(name: '1st building')
    model = update_record_from_params(model, :update, :first_name, :last_name, first_name: 'Name', last_name: 'Last')
    assert_equal 'Name', model.first_name
    assert_equal 'Last', model.last_name
    assert model.buildings.present?, 'buildings should not be cleared'
    assert model.save
    assert_equal 1, model.buildings_count
  end

  def test_avoid_changes_sets_collection_inverses_without_duplicate_children
    assert_unsaved_collection_inverses(Person.new)
  end

  def test_avoid_changes_sets_collection_inverses_for_saved_parent
    assert_unsaved_collection_inverses(Person.create!)
  end

  def test_saving_unexpected_column_is_ignored
    model = Person.new(first_name: 'First', last_name: 'Last')
    model.buildings.build(name: '1st building')
    assert model.save

    model = update_record_from_params(model, :update, :first_name, first_name: 'Name', last_name: 'Surname')
    assert_equal 'Name', model.first_name
    assert_equal 'Last', model.last_name
    assert model.buildings.present?, 'buildings should not be cleared'
    assert model.save
  end

  def test_saving_multiparameter_attribute
    model = update_record_from_params(Contact.new, :update, :first_name, :birthday, :first_name => 'Diego', :last_name => 'Velazquez', 'birthday(1i)' => '1599', 'birthday(2i)' => '6', 'birthday(3i)' => '6')
    assert_equal 'Diego', model.first_name
    assert_equal Date.new(1599, 6, 6), model.birthday
  end

  def test_saving_locking_column
    category = Category.create!(name: 'Original')

    model = update_record_from_params(
      category,
      :update,
      :name,
      name: 'Updated',
      lock_version: category.lock_version.to_s
    )

    assert_equal 'Updated', model.name
    assert_equal category.lock_version, model.lock_version
    assert model.save
    assert_equal category.lock_version + 1, model.lock_version
  end

  def test_saving_has_many_through_singular_association
    person = Person.create!(first_name: 'Resident')
    building = Building.create!(name: 'Home', owner: person)
    original_floor = Floor.create!(number: 1, building: building)
    selected_floors = [Floor.create!(number: 2), Floor.create!(number: 3)]

    model = update_record_from_params(
      person,
      :update,
      :primary_building_floors,
      primary_building_floors: ['', *selected_floors.map { |floor| floor.id.to_s }]
    )

    assert_equal selected_floors.map(&:id), model.reload.primary_building_floors.map(&:id)
    assigned_building_ids = selected_floors.map { |floor| floor.reload.building_id }
    assert_equal [building.id, building.id], assigned_building_ids
    assert_not Floor.exists?(original_floor.id)
  end

  def test_saving_datetime_and_invalid_datetime
    config = ActiveScaffold::Config::Core.new(Task)
    config.columns[:created_at].form_ui = :datetime
    @controller.stubs(:active_scaffold_config_for).with(Task).returns(config)

    model = update_record_from_params(
      Task.new,
      :create,
      :created_at,
      created_at: '2026-11-20 14:30'
    )

    assert_equal Time.zone.local(2026, 11, 20, 14, 30), model.created_at

    invalid_model = update_record_from_params(
      Task.new,
      :create,
      :created_at,
      created_at: 'not a datetime'
    )
    assert_nil invalid_model.created_at
    assert_includes invalid_model.errors[:created_at], 'is invalid'
  end

  def test_saving_month_form_ui_to_date_column
    config = ActiveScaffold::Config::Core.new(Contact)
    config.columns[:birthday].form_ui = :month
    @controller.stubs(:active_scaffold_config_for).with(Contact).returns(config)

    model = update_record_from_params(Contact.new, :create, :birthday, birthday: '2026-11')

    assert_equal Date.new(2026, 11, 1), model.birthday
  end

  def test_non_association_multiple_inputs_remove_blank_values
    column = @controller.active_scaffold_config_for(ModelStub).columns[:a]

    %i[select_multiple checkboxes].each do |form_ui|
      column.form_ui = form_ui
      model = update_record_from_params(
        ModelStub.new,
        :create,
        :a,
        a: ['', 'first', nil, 'second']
      )

      assert_equal %w[first second], model.a, form_ui
    end
  ensure
    column.form_ui = nil
  end

  def test_attribute_is_empty_recurses_into_hashes_and_arrays
    assert @controller.send(
      :attribute_is_empty?, 'first_name', Person, {'last_name' => '', 'adult' => '0'}
    )
    assert_not @controller.send(
      :attribute_is_empty?, 'first_name', Person, {'last_name' => 'Lovelace'}
    )
    assert @controller.send(:attribute_is_empty?, 'first_name', Person, ['', nil])
    assert_not @controller.send(:attribute_is_empty?, 'first_name', Person, ['', 'Ada'])
  end

  def test_date_select_multipart_values_are_ignored_when_checking_empty_nested_attributes
    html = ApplicationController.helpers.date_select(:record, :birthday)
    names = Nokogiri::HTML.fragment(html).css('select').pluck('name')

    assert_equal(
      %w[record[birthday(1i)] record[birthday(2i)] record[birthday(3i)]],
      names
    )
    assert @controller.send(:mulitpart_ignored?, 'birthday(1i)', Contact)
    assert_not @controller.send(:mulitpart_ignored?, 'first_name(1i)', Contact)
    assert @controller.send(
      :attributes_hash_is_empty?,
      {'birthday(1i)' => '2026', 'birthday(2i)' => '11', 'birthday(3i)' => '20'},
      Contact
    )
  end

  def test_saving_has_many_select
    buildings = Array.new(2) { Building.create }
    model = update_record_from_params(Person.new, :create, :first_name, :last_name, :buildings, first_name: 'First', last_name: '', buildings: ['', *buildings.map { |b| b.id.to_s }]) # checkbox_list always add a hidden tag with empty value
    assert_equal 'First', model.first_name
    assert_nil model.last_name
    assert_equal buildings.map(&:id), model.building_ids
    assert_equal buildings.map(&:id), model.buildings.map(&:id)
    assert_equal model, model.buildings[0].owner
    assert model.save
    assert_equal 2, model.reload.buildings_count

    model = update_record_from_params(model, :update, :first_name, :last_name, :buildings, first_name: 'Name', last_name: 'Last', buildings: ['']) { raise ActiveRecord::Rollback }
    assert_equal 'Name', model.first_name
    assert_equal 'Last', model.last_name
    assert_equal [model.id] * 2, buildings.map { |b| b.reload.owner_id }, 'owners should not be saved'
    assert model.building_ids.blank?, 'buildings should be cleared'
    assert model.buildings.blank?, 'buildings should be cleared'
    assert_equal 0, model.buildings.size
    assert_equal 2, model.reload.buildings_count

    model = update_record_from_params(model, :update, :first_name, :last_name, :buildings, first_name: 'Name', last_name: 'Last', buildings: [''])
    assert_equal 'Name', model.first_name
    assert_equal 'Last', model.last_name
    assert model.building_ids.blank?, 'buildings should be cleared'
    assert model.buildings.blank?, 'buildings should be cleared'
    assert_equal [nil] * 2, buildings.map { |b| b.reload.owner_id }, 'buildings should be saved'
    assert model.save
    assert_equal 0, model.reload.buildings_count
  end

  def test_saving_belongs_to_select_for_has_one_reverse
    person = Person.create
    assert person.persisted?
    assert_equal 0, person.floors_count

    model = update_record_from_params(Floor.new, :create, :number, :tenant, number: '1', tenant: person.id.to_s)
    assert_equal 1, model.number
    assert_equal person.id, model.tenant_id
    assert_equal person, model.tenant
    assert model.save
    assert_equal 1, person.reload.floors_count

    model = update_record_from_params(model, :update, :number, :tenant, number: '1', tenant: '')
    assert_equal 1, model.number
    assert_nil model.tenant_id, 'tenant should be cleared'
    assert_nil model.tenant, 'tenant should be cleared'
    assert_equal person.id, Floor.find(model.id).tenant_id, 'floor should not be saved yet'
    assert model.save
    assert_nil Floor.find(model.id).tenant_id, 'floor should be saved'
    assert_equal 0, person.reload.floors_count

    model = update_record_from_params(model, :create, :number, :tenant, number: '1', tenant: person.id.to_s)
    assert_equal 1, model.number
    assert_equal person.id, model.tenant_id
    assert_equal person, model.tenant
    assert model.save
    assert_equal 1, person.reload.floors_count
  end

  def test_saving_belongs_to_select_for_has_many_reverse
    person = Person.create
    assert person.persisted?
    assert_equal 0, person.buildings_count

    model = update_record_from_params(Building.new, :create, :name, :owner, name: 'Tower', owner: person.id.to_s)
    assert_equal 'Tower', model.name
    assert_equal person.id, model.owner_id
    assert_equal person, model.owner
    assert model.save
    assert_equal 1, person.reload.buildings_count

    model = update_record_from_params(model, :update, :name, :owner, name: 'Tower', owner: '')
    assert_equal 'Tower', model.name
    assert_nil model.owner_id, 'owner should be cleared'
    assert_nil model.owner, 'owner should be cleared'
    assert_equal person.id, Building.find(model.id).owner_id, 'building should not be saved yet'
    assert model.save
    assert_nil Building.find(model.id).owner_id, 'building should be saved'
    assert_equal 0, person.reload.buildings_count

    model = update_record_from_params(model, :create, :name, :owner, name: 'Tower', owner: person.id.to_s)
    assert_equal 'Tower', model.name
    assert_equal person.id, model.owner_id
    assert_equal person, model.owner
    assert model.save
    assert_equal 1, person.reload.buildings_count
  end

  def test_saving_has_one_select
    floor = Floor.create
    assert floor.persisted?

    model = update_record_from_params(Person.new, :create, :first_name, :floor, first_name: 'Name', floor: floor.id.to_s)
    assert_equal 'Name', model.first_name
    assert model.floor.present?
    assert_equal floor.id, model.floor.id
    assert_equal model, model.floor.tenant
    assert_nil floor.reload.tenant_id, 'tenant_id should not be saved yet'
    assert model.save
    assert_equal model.id, floor.reload.tenant_id, 'tenant_id should be saved'

    model = update_record_from_params(model, :update, :first_name, :floor, first_name: 'First', floor: '') { raise ActiveRecord::Rollback }
    assert_equal 'First', model.first_name
    assert_equal model.id, floor.reload.tenant_id, 'previous car should not be saved and nullified'
    assert_nil model.floor, 'floor should be cleared'

    model.reload
    model = update_record_from_params(model, :update, :first_name, :floor, first_name: 'First', floor: '')
    assert_equal 'First', model.first_name
    assert_nil floor.reload.tenant_id, 'previous car should be saved and nullified'
    assert_nil model.floor, 'floor should be cleared'
    assert model.save
  end

  def test_saving_has_one_through_select
    building = Building.create
    assert building.persisted?
    assert building.floors.create(number: 2)

    model = update_record_from_params(Person.new, :create, :first_name, :home, first_name: 'Name', home: building.id.to_s)
    assert_equal 'Name', model.first_name
    assert model.home.present?
    assert model.floor.present?
    assert_equal [nil], building.floors.reload.map(&:tenant_id), 'floor should not be saved yet'
    assert model.save
    assert_equal model.id, model.floor.tenant_id, 'tenant_id should be saved'
    assert_equal [nil, model.id], building.floors.reload.map(&:tenant_id)

    model = update_record_from_params(model, :update, :first_name, :home, first_name: 'First', home: '') { raise ActiveRecord::Rollback }
    assert_equal 'First', model.first_name
    assert_equal [nil, model.id], building.floors.reload.map(&:tenant_id), 'previous floor should not be deleted'
    assert_nil model.home, 'home should be cleared'

    model.reload
    model = update_record_from_params(model, :update, :first_name, :home, first_name: 'First', home: '')
    assert_equal 'First', model.first_name
    assert_equal [nil], building.floors.reload.map(&:tenant_id), 'previous floor should be deleted'
    assert_nil model.home, 'home should be cleared'
    assert model.save
  end

  def test_saving_has_many_through_select
    people = Array.new(2) { Person.create }
    assert people.all?(&:persisted?)

    model = update_record_from_params(Building.new, :create, :name, :tenants, name: 'Tower', tenants: ['', *people.map { |b| b.id.to_s }]) # checkbox_list always add a hidden tag with empty value
    assert_equal 'Tower', model.name
    assert model.tenants.present?
    assert_equal [nil] * 2, people.map(&:reload_floor), 'floor should not be saved yet'
    assert model.save
    assert_equal [model.id] * 2, model.floors.map(&:building_id)
    assert_equal [model.id] * 2, people.map { |p| p.reload_floor.building_id }, 'floor should be saved'

    model = update_record_from_params(model, :update, :name, :tenants, name: 'Skyscrapper', tenants: ['']) { raise ActiveRecord::Rollback }
    assert_equal 'Skyscrapper', model.name
    assert_equal [model.id] * 2, people.map { |p| p.reload_floor.building_id }, 'previous floor should not be deleted'
    assert model.tenants.empty?, 'tenants should be cleared'

    model.reload
    model = update_record_from_params(model, :update, :name, :tenants, name: 'Skyscrapper', tenants: [''])
    assert_equal 'Skyscrapper', model.name
    assert_equal [nil] * 2, people.map(&:reload_floor), 'previous floor should be deleted'
    assert model.tenants.empty?, 'tenants should be cleared'
    assert model.save
  end

  def test_saving_has_many_crud_with_error
    building = Building.create(name: 'First')
    key = Time.now.to_i.to_s
    floors = {'0' => '', key => {:number => '', 'tenant' => '', :number_required => true}}
    model = update_record_from_params(building, :create, :name, :floors, name: 'First', floors: floors)
    assert_equal 'First', model.name
    assert_equal 1, model.floors.size
    assert model.floors.first.errors.present?
    assert_not model.floors.first.persisted?
  end

  def test_saving_has_many_crud_and_belongs_to_select
    floor = Floor.create
    people = Array.new(2) { Person.create }
    key = Time.now.to_i.to_s
    floors = {
      '0' => '',
      floor.id.to_s => {number: '1', tenant: '', id: floor.id.to_s},
      key => {:number => '2', 'tenant' => people.first.id.to_s},
      key.succ => {:number => '4', 'tenant' => people.last.id.to_s},
      key.succ.succ => {:number => '', 'tenant' => ''}
    }
    model = update_record_from_params(Building.new, :create, :name, :floors, name: 'First', floors: floors)
    assert_equal 'First', model.name
    assert_equal 3, model.floors.size
    assert_equal floor.id, model.floors.first.id
    assert_equal [nil, *people.map(&:id)], model.floors.map(&:tenant_id)
    assert_equal model, model.floors[0].building
    assert model.save
    assert_equal([1, 1], people.map { |p| p.reload.floors_count })
    assert_equal 3, model.reload.floors_count

    last_floor = model.floors.last
    floors = {'0' => '', floor.id.to_s => {number: '1', tenant: '', id: floor.id.to_s}, last_floor.id.to_s => {:number => '4', 'tenant' => people.last.id.to_s, :id => last_floor.id.to_s}}
    model = update_record_from_params(model, :create, :name, :floors, name: 'First', floors: floors)
    assert_equal 'First', model.name
    assert_equal 2, model.floors.size
    assert_equal floor.id, model.floors.first.id
    assert_equal [nil, last_floor.tenant_id], model.floors.map(&:tenant_id)
    assert model.save
    assert_equal 2, model.reload.floors_count

    floors = {'0' => '', floor.id.to_s => {number: '1', tenant: '', id: floor.id.to_s}}
    new_model = update_record_from_params(Building.create, :create, :name, :floors, name: 'Last', floors: floors)
    assert_equal 'Last', new_model.name
    assert_equal 1, new_model.floors.size
    assert_equal floor.id, new_model.floors.first.id
    assert_equal [nil], new_model.floors.map(&:tenant_id)
    assert new_model.save
    assert_equal 1, new_model.reload.floors_count
    assert_equal 1, model.reload.floors_count

    model = update_record_from_params(model, :update, :name, :floors, name: 'Tower', floors: {'0' => ''})
    assert_equal 'Tower', model.name
    assert model.floors.blank?, 'floors should be cleared'
    assert model.save
    assert_equal 0, model.reload.floors_count
  end

  def test_saving_belongs_to_crud
    person = Person.create
    assert person.persisted?

    model = update_record_from_params(Car.new, :create, :brand, :person, brand: 'Ford', person: {first_name: 'First'})
    assert_equal 'Ford', model.brand
    assert model.person.present?
    assert model.person.new_record?
    assert model.save
    assert model.person.persisted?

    model = update_record_from_params(model, :update, :brand, :person, brand: 'Ford', person: {first_name: 'First', id: person.id.to_s})
    assert_equal 'Ford', model.brand
    assert model.person.present?
    assert_equal person.id, model.person.id
    assert model.save

    model = update_record_from_params(model, :update, :brand, :person, brand: 'Mercedes', person: {first_name: ''})
    assert_equal 'Mercedes', model.brand
    assert_nil model.person
    assert model.save
  end

  def test_saving_belongs_to_crud_with_boolean
    model = update_record_from_params(Car.new, :create, :brand, :person, brand: 'Ford', person: {first_name: '', adult: '0'})
    assert_equal 'Ford', model.brand
    assert model.save
    assert_nil model.person

    model = update_record_from_params(model, :update, :brand, :person, brand: 'Mercedes', person: {first_name: '', adult: '1'})
    assert_equal 'Mercedes', model.brand
    assert model.person.present?
    assert model.save
    assert model.person.persisted?
  end

  def test_saving_has_one_crud
    car = Car.create brand: 'Renault'
    assert car.persisted?

    model = update_record_from_params(Person.new, :create, :first_name, :car, first_name: 'First', car: {brand: 'Ford'})
    assert_equal 'First', model.first_name
    assert model.car.present?
    assert model.car.new_record?
    assert_equal model, model.car.person
    assert model.save
    assert model.car.persisted?

    model = update_record_from_params(Person.new, :create, :first_name, :car, first_name: 'First', car: {brand: 'Peugeot', id: car.id.to_s})
    assert_equal 'First', model.first_name
    assert model.car.present?
    assert_equal car.id, model.car.id
    assert_nil car.reload.person_id, 'person_id should not be saved yet'
    assert_equal 'Peugeot', model.car.brand
    assert_equal 'Renault', car.reload.brand, 'brand should not be saved yet'
    assert model.save
    assert_equal model.id, car.reload.person_id, 'person_id should be saved'

    model = update_record_from_params(model, :update, :first_name, :car, first_name: 'First', car: {brand: 'Mercedes', id: car.id.to_s})
    assert_equal 'First', model.first_name
    assert model.car.present?
    assert_equal 'Mercedes', model.car.brand
    assert model.save
    assert model.save_associated
    assert_equal 'Mercedes', car.reload.brand, 'brand should be saved'

    model = update_record_from_params(model, :update, :first_name, :car, first_name: 'First', car: {brand: 'Mercedes'})
    assert_equal 'First', model.first_name
    assert_nil Car.where(id: car.id).first, 'previous car should be deleted'
    assert model.car.present?
    assert_not_equal car.id, model.car.id
    assert model.save

    car = model.car.reload
    model = update_record_from_params(model, :update, :first_name, :car, first_name: 'Name', car: {brand: ''})
    assert_equal 'Name', model.first_name
    assert_nil Car.where(id: car.id).first, 'previous car should be deleted'
    assert_nil model.car
    assert model.save
  end

  def test_saving_belongs_to_polymorphic_select
    person = Person.create
    assert person.persisted?

    model = update_record_from_params(Contact.new, :create, :first_name, :contactable_type, :contactable, first_name: 'First', contactable_type: person.class.name, contactable: person.id.to_s)
    assert_equal 'First', model.first_name
    assert_equal person.class.name, model.contactable_type
    assert_equal person.id, model.contactable_id
    assert_equal person, model.contactable
    assert model.save
    assert_equal 1, person.reload.contacts_count

    model = update_record_from_params(model, :update, :first_name, :contactable_type, :contactable, first_name: 'Name', contactable_type: person.class.name, contactable: '')
    assert_equal 'Name', model.first_name
    assert_nil model.contactable_id, 'contactable should be cleared'
    assert_nil model.contactable, 'contactable should be cleared'
    assert_equal person.id, Contact.find(model.id).contactable_id, 'contact should not be saved yet'
    assert model.save
    assert_nil Contact.find(model.id).contactable_id, 'contact should be saved'
    assert_equal 0, person.reload.contacts_count
  end

  def test_saving_has_many_polymorphic_select
    contacts = Array.new(2) { Contact.create }

    model = update_record_from_params(Person.new, :create, :first_name, :contacts, first_name: 'Me', contacts: ['', contacts.first.id.to_s])
    assert_equal 'Me', model.first_name
    assert model.contacts.present?
    assert model.save
    assert_equal [model.id], model.contacts.map(&:contactable_id)
    assert_equal model.id, contacts.first.reload.contactable.id, 'contactable should be saved'
    assert_equal 1, model.reload.contacts_count

    model = update_record_from_params(model, :update, :first_name, :contacts, first_name: 'Name', contacts: ['', *contacts.map { |c| c.id.to_s }])
    assert_equal 'Name', model.first_name
    assert model.contacts.present?
    assert model.save
    assert_equal [model.id] * 2, model.contacts.map(&:contactable_id)
    assert_equal [model.id] * 2, contacts.map { |c| c.reload.contactable.id }, 'contactable should be saved'
    assert_equal 2, model.reload.contacts_count

    model = update_record_from_params(model, :update, :first_name, :contacts, first_name: 'Name', contacts: [''])
    assert_equal 'Name', model.first_name
    assert model.contacts.empty?
    assert model.save
    assert_equal [nil] * 2, contacts.map { |c| c.reload.contactable }, 'contactable should be saved'
    assert_equal 0, model.reload.contacts_count
  end

  def test_saving_habtm_select
    roles = Array.new(2) { Role.create }

    model = update_record_from_params(Person.new, :create, :first_name, :roles, first_name: 'Me', roles: ['', roles.first.id.to_s])
    assert_equal 'Me', model.first_name
    assert model.roles.present?
    assert model.save
    assert_equal [[model.id]], model.roles.map(&:person_ids)
    assert_equal [model.id], roles.first.reload.person_ids, 'role should be saved'

    model = update_record_from_params(model, :update, :first_name, :roles, first_name: 'Name', roles: ['', *roles.map { |c| c.id.to_s }])
    assert_equal 'Name', model.first_name
    assert model.roles.present?
    assert model.save
    assert_equal [[model.id]] * 2, model.roles.map(&:person_ids)
    assert_equal [[model.id]] * 2, roles.map { |r| r.reload.person_ids }, 'roles should be saved'

    model = update_record_from_params(model, :update, :first_name, :roles, first_name: 'Name', roles: [''])
    assert_equal 'Name', model.first_name
    assert model.roles.empty?
    assert model.save
    assert roles.all? { |r| r.reload.people.empty? }, 'roles should be saved'
  end

  protected

  def assert_unsaved_collection_inverses(person)
    columns = build_action_columns(person, :create, :buildings)
    attributes = {buildings: {'0' => '', 'new_1' => {name: 'First'}, 'new_2' => {name: 'Second'}}}.with_indifferent_access

    assert_no_difference('Building.count') do
      @controller.update_record_from_params(person, columns, attributes, avoid_changes: true)
    end

    assert_equal 2, person.buildings.size
    assert_equal %w[First Second], person.buildings.map(&:name)
    person.buildings.each do |building|
      assert_same person, building.owner
      if person.persisted?
        assert_equal person.id, building.owner_id
      else
        assert_nil building.owner_id
      end
      assert building.new_record?
    end
  ensure
    ActiveScaffold::Registry.constraint_columns.clear
  end

  def update_record_from_params(record, action, *columns, &)
    params = columns.extract_options!.with_indifferent_access
    new_record = nil
    record.class.transaction do
      record = record.class.find(record.id) if record.persisted?
      new_record = @controller.update_record_from_params(record, build_action_columns(record, action, columns), params)
      yield if block_given?
      ActiveScaffold::Registry.constraint_columns.clear
    end
    new_record
  end

  def build_action_columns(record, action, *columns)
    config = @controller.active_scaffold_config_for(record.class)
    config.build_action_columns(action, columns)
  end
end

class AttributeParamsPersistenceTest < ActiveSupport::TestCase
  def setup
    @controller = Controller.new
  end

  def test_saving_collection_children_after_parent_with_autosave_disabled
    assert_collection_children_saved_after_parent(:buildings, Building, :owner_id,
                                                  {name: 'First'}, {name: 'Second'})
  end

  def test_saving_polymorphic_collection_children_after_parent_with_autosave_disabled
    assert_collection_children_saved_after_parent(:contacts, Contact, :contactable_id,
                                                  {first_name: 'First'}, {first_name: 'Second'})
  end

  protected

  def assert_collection_children_saved_after_parent(association_name, child_class, foreign_key, *child_attributes)
    person = Person.new
    reflection = Person.reflect_on_association(association_name)
    options = reflection.options.merge(autosave: false)
    reflection.stubs(:options).returns(options)
    attributes = {association_name => {'0' => '', 'new_1' => child_attributes.first,
                                       'new_2' => child_attributes.last}}.with_indifferent_access
    columns = @controller.active_scaffold_config_for(Person).build_action_columns(:create, [association_name])

    @controller.update_record_from_params(person, columns, attributes)
    children = person.public_send(association_name).to_a
    assert_equal 2, children.size
    assert_equal 2, children.uniq.size
    assert_no_difference("#{child_class}.count") { person.save! }
    assert children.all?(&:new_record?)

    assert_difference("#{child_class}.count", 2) { person.save_associated! }

    assert_equal([person.id, person.id], children.map { |child| child.reload.public_send(foreign_key) })
    assert_equal children.map(&:id).sort, person.public_send(association_name).reload.map(&:id).sort
    assert_equal(%w[Person Person], children.map { |child| child.public_send(reflection.type) }) if reflection.type
  ensure
    ActiveScaffold::Registry.constraint_columns.clear
  end
end

class Controller
  def self.helper_method(*); end

  def self.before_action(*); end

  include ActiveScaffold::Core
  include ActiveScaffold::Helpers::ControllerHelpers
  include ActiveScaffold::Finder
  include ActiveScaffold::AttributeParams

  public :update_record_from_params

  def logger
    @logger ||= Rails.logger
  end

  def flash
    @flash ||= ActionDispatch::Flash::FlashHash.new
  end

  def params_hash?(value)
    value.is_a? Hash
  end

  def params_hash(value)
    value
  end
end
