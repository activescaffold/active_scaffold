# frozen_string_literal: true

require 'test_helper'

class NestedScopeTest < ActionDispatch::IntegrationTest
  setup do
    RequestStore.clear!
    @project = Project.create!(name: 'Parent')
  end

  test 'unregistered methods are rejected before invoking the parent record' do
    Project.any_instance.expects(:destroy).never

    assert_no_difference 'Project.count' do
      get '/projects.json', params: {
        parent_scaffold: 'projects', named_scope: 'destroy', project_id: @project.id
      }
    end

    assert_response :bad_request
  end

  test 'registered scopes can retrieve nested records' do
    task = Task.create!(project: @project, name: 'Nested task')
    other_task = Task.create!(name: 'Other task')

    get '/tasks.json', params: {
      parent_scaffold: 'projects', named_scope: 'tasks', project_id: @project.id
    }

    assert_response :success
    ids = response.parsed_body.map { |record| record['id'] }
    assert_includes ids, task.id
    assert_not_includes ids, other_task.id
  end
end
