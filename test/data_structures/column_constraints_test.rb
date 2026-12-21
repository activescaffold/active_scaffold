# frozen_string_literal: true

require 'test_helper'

class ColumnConstraintsTest < ActiveSupport::TestCase
  class Ticket < ActiveRecord::Base
    self.table_name = 'tasks'
    enum :category_id, {general: 1, urgent: 2}, prefix: :category
    attribute :description, :string
    attribute :label, :string
    attribute :status, :string
    validates :description, presence: true, except_on: :update
    validates :label, presence: true, allow_nil: true, on: :create
    validates :label, presence: true, allow_blank: true, on: :update
    validates :status, inclusion: {in: ['open', 'closed', nil]}
    validates :name, length: {minimum: 2, maximum: 50}
    validates :name, length: {maximum: 12}, on: :create
    validates :name, length: {minimum: 5}, on: :update
    validates :name, length: {is: 3}, if: :persisted?
    validates :priority, inclusion: {in: %w[low medium high]}, allow_nil: true
    validates :project_id, numericality: {greater_than: 0, less_than_or_equal_to: 30}
    validates :project_id, numericality: {in: 4...18}, on: :create
    validates :project_id, numericality: {greater_than: :dynamic_minimum}, on: :update
    validates :project_id, numericality: {less_than: 4}, unless: :persisted?
  end

  def column(name)
    ActiveScaffold::DataStructures::Column.new(name, Ticket)
  end

  def test_lengths_use_common_and_action_specific_validations
    name = column(:name)
    assert_equal 2, name.constraints.min_length
    assert_equal 50, name.constraints.max_length
    assert_equal 12, name.constraints(:create).max_length
    assert_equal 5, name.constraints(:update).min_length
    assert_equal 50, name.constraints(:update).max_length
    assert_not name.constraints.nullable?
  end

  def test_numeric_bounds_keep_strict_comparisons_and_skip_dynamic_limits
    project = column(:project_id)
    assert_nil project.constraints.minimum
    assert_equal 0, project.constraints.exclusive_minimum
    assert_equal 4, project.constraints(:create).minimum
    assert_equal 18, project.constraints(:create).exclusive_maximum
    assert_equal 30, project.constraints(:update).maximum
    assert_nil project.constraints(:update).exclusive_maximum
    assert_equal 0, project.constraints(:update).exclusive_minimum
    assert_predicate project.constraints, :integer?
    assert_not project.constraints.nullable?
  end

  def test_enum_returns_keys_and_intersects_static_values
    assert_equal %w[general urgent], column(:category_id).constraints.enum
    priority = column(:priority)
    assert_predicate priority.constraints, :nullable?
    assert_equal %w[low medium high], priority.constraints.enum
    priority.form_ui = :radio
    priority.options[:options] = ['low', %w[High high], %w[Invalid other]]
    assert_equal %w[low high], priority.constraints.enum
    priority.options[:options] = -> { flunk 'do not execute dynamic choices' }
    assert_equal %w[low medium high], priority.constraints.enum
  end

  def test_validators_that_permit_nil_do_not_require_the_column
    label = column(:label)
    assert_not label.required?(:create)
    assert_predicate label.constraints(:create), :nullable?
    assert_equal 1, label.constraints(:create).min_length
    assert_not label.required?(:update)
    assert_predicate label.constraints(:update), :nullable?
    assert_nil label.constraints(:update).min_length
    assert_not column(:status).required?(:create)
    assert_predicate column(:status).constraints, :nullable?
  end

  def test_context_and_explicit_form_limits
    description = column(:description)
    assert_not description.constraints(:create).nullable?
    assert_predicate description.constraints(:update), :nullable?
    assert_nil description.constraints.min_length
    assert_equal 1, description.constraints(:create).min_length
    description.options[:maxlength] = 15
    assert_equal 15, description.constraints.max_length

    project = column(:project_id)
    project.form_ui = [:number, {min: 2, max: 12}]
    assert_equal 2, project.constraints.minimum
    assert_equal 4, project.constraints(:create).minimum
    assert_equal 12, project.constraints.maximum
  end

  def test_proxy_options_and_non_nullable_database_column
    assert_not ActiveScaffold::DataStructures::Column.new(:floors_count, Building).constraints.nullable?
    priority = column(:priority)
    proxy = ActiveScaffold::DataStructures::ProxyColumn.new(priority)
    proxy.form_ui = [:select, {options: %w[high]}]
    assert_equal ['high'], proxy.constraints.enum
    assert_equal %w[low medium high], priority.constraints.enum
  end
end
