# frozen_string_literal: true

class CustomActionPeopleController < ApplicationController
  active_scaffold :person do |config|
    config.actions = %i[list show create update]
    config.columns = %i[first_name last_name]
    config.custom_actions.add :rename, type: :member, submit_method: :patch,
                                      columns: [:first_name], title: 'Rename person', confirm: 'Rename?' do |record, input|
      if input[:first_name] == 'invalid'
        record.errors.add(:base, 'Cannot rename this person')
        self.successful = false
      else
        self.successful = record.update(first_name: input[:first_name])
      end
    end
    config.custom_actions.add :summary, type: :member, submit_method: :get, columns: [:last_name], title: 'Summary' do |record, _input|
      @headline = "Summary for #{record.first_name}"
    end
    config.custom_actions.add :activate, type: :member, submit_method: :post, permission: :activate_person do |record, _input|
      self.successful = record.update(first_name: 'Activated')
    end
    config.custom_actions.add :activate_all, type: :collection, submit_method: :post do |record, _input|
      raise 'Collection actions must not receive a record' if record

      Person.update_all(first_name: 'Activated')
    end
    config.custom_actions.add :rename_all, type: :collection, submit_method: :post, columns: [:first_name] do |record, input|
      raise 'Collection actions must not receive a record' if record

      Person.update_all(first_name: input[:first_name])
    end
    config.custom_actions.add :custom_summary, type: :member, view: 'custom_summary'
    config.custom_actions.add :custom_form, type: :member, submit_method: :post, columns: [:first_name], view: 'custom_fields'
    config.custom_actions.add :guarded, type: :member, submit_method: :post, security_method: :guarded_allowed? do |record, _input|
      record.update!(first_name: 'Should not happen')
    end
    menu = config.action_links.collection.subgroup(:tools, 'Tools')
    menu.click_menu = true
    menu.add :index, label: 'Refresh list', position: false
    menu.add :activate_all, label: 'Restricted command', method: :post, position: false,
                            security_method: :guarded_allowed?
  end

  protected

  def prepare_rename
    super
    @headline = 'Prepared rename' if params[:prepared]
  end

  def guarded_allowed?(_record = nil)
    false
  end
end
