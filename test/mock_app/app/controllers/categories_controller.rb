class CategoriesController < ApplicationController
  before_action :configure_request

  active_scaffold do |conf|
    conf.subform.columns = [:name]
    conf.sti_children = [:special_category]
    conf.create.refresh_list = true
    conf.delete.refresh_list = true
  end

  def rename
    process_action_link_action { |record| record.update!(name: 'Renamed category') }
  end

  def rename_all
    process_action_link_action { Category.update_all(name: 'Renamed collection') }
  end

  protected

  def do_destroy(record)
    return super unless params[:force_destroy_failure]

    record.errors.add(:base, 'This category cannot be deleted')
    self.successful = false
  end

  def configure_request
    active_scaffold_config.update.multipart = true if params[:multipart_form]
  end
end
