# frozen_string_literal: true

require 'test_helper'

class NestedInfoTest < ActiveSupport::TestCase
  def test_registered_named_scope_is_accepted
    ['tasks', :tasks].each do |scope|
      nested = ActiveScaffold::DataStructures::NestedInfo.get(
        Task, parent_scaffold: 'projects', named_scope: scope, project_id: '42'
      )

      assert_equal :tasks, nested.scope
      assert_equal Project, nested.parent_model
      assert_equal '42', nested.parent_id
    end
  end

  def test_unregistered_named_scopes_are_rejected
    %w[destroy delete save touch reload lock! milestones].each do |scope|
      assert_raises(ActionController::BadRequest) do
        ActiveScaffold::DataStructures::NestedInfo.get(
          Task, parent_scaffold: 'projects', named_scope: scope, project_id: '42'
        )
      end
    end
  end

  def test_malformed_named_scopes_are_rejected
    [nil, [], {}, 1, true].each do |scope|
      assert_raises(ActionController::BadRequest) do
        ActiveScaffold::DataStructures::NestedInfo.get(
          Task, parent_scaffold: 'projects', named_scope: scope, project_id: '42'
        )
      end
    end
  end

  def test_named_scopes_are_checked_against_the_selected_parent
    assert_raises(ActionController::BadRequest) do
      ActiveScaffold::DataStructures::NestedInfo.get(
        Task, parent_scaffold: 'people', named_scope: 'tasks', person_id: '42'
      )
    end
  end

  def test_malformed_parent_scaffold_raises_bad_request
    error = assert_raises(ActionController::BadRequest) do
      ActiveScaffold::DataStructures::NestedInfo.get(
        Task,
        parent_scaffold: 'activities.', association: 'notes'
      )
    end

    assert_equal 'wrong constant name Activities.Controller', error.message
    assert_instance_of NameError, error.cause
  end

  def test_invalid_nested_association_raises_bad_request
    error = assert_raises(ActionController::BadRequest) do
      ActiveScaffold::DataStructures::NestedInfo.get(
        Task,
        parent_scaffold: 'projects', association: 'unknown'
      )
    end

    assert_equal 'Invalid nested association "unknown" for Project', error.message
  end
end
