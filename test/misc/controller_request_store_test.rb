# frozen_string_literal: true

require 'test_helper'

module RequestStoreTestControllers
  class FirstController < ApplicationController
    active_scaffold :person do |config|
      config.columns[:first_name].label = 'First controller'
    end

    def probe
      ActiveScaffold::Registry.constraint_columns[:person] << :first_name
      ActiveScaffold::Registry.unauthorized_columns[:person] << :last_name
      ActiveScaffold::Registry.column_links[:person] = :link
      ActiveScaffold::Registry.cache(:test) { :cached }
      label = active_scaffold_config.columns[:first_name].label
      active_scaffold_config.columns.override(:first_name).label = 'Changed during request'
      render plain: label
    end

    def fail_request
      active_scaffold_config
      raise 'Request failed'
    end
  end

  class SecondController < ApplicationController
    active_scaffold :person do |config|
      config.columns[:first_name].label = 'Second controller'
    end

    def probe
      render plain: active_scaffold_config.columns[:first_name].label
    end
  end
end

class ControllerRequestStoreTest < ActionController::TestCase
  tests RequestStoreTestControllers::FirstController

  setup do
    @routes = ActionDispatch::Routing::RouteSet.new
    @routes.draw do
      get 'first/probe', to: 'request_store_test_controllers/first#probe'
      get 'first/fail_request', to: 'request_store_test_controllers/first#fail_request'
      get 'second/probe', to: 'request_store_test_controllers/second#probe'
    end
  end

  test 'successive requests discard per-request column overrides' do
    2.times do
      get :probe
      assert_response :success
      assert_equal 'First controller', response.body
    end
  end

  test 'controllers for the same model use their own configuration' do
    get :probe
    assert_equal 'First controller', response.body

    @controller = RequestStoreTestControllers::SecondController.new
    get :probe
    assert_equal 'Second controller', response.body
  end

  test 'state created before the request is discarded' do
    settings = RequestStoreTestControllers::FirstController.active_scaffold_config.new_user_settings({}, ActionController::Parameters.new)
    settings.columns.override(:first_name).label = 'Stale configuration'

    get :probe

    assert_equal 'First controller', response.body
  end

  test 'failed requests clear scaffold state and preserve unrelated data' do
    RequestStore.store[:other_library] = sentinel = Object.new

    error = assert_raises(RuntimeError) { get :fail_request }

    assert_equal 'Request failed', error.message
    assert_nil RequestStore.store[:attr_Registry_user_settings]
    assert_same sentinel, RequestStore.store[:other_library]
  ensure
    RequestStore.store.delete(:other_library)
  end

  test 'successful requests clear all scaffold registry stores and preserve unrelated data' do
    RequestStore.store[:other_library] = sentinel = Object.new
    get :probe

    assert_equal({other_library: sentinel}, RequestStore.store)
  ensure
    RequestStore.store.delete(:other_library)
  end
end

class ControllerRequestStoreLifecycleTest < ActiveSupport::TestCase
  class BaseLifecycle
    def before_setup
      @setup_store = RequestStore.store.dup
    end

    def after_teardown
      raise 'Teardown failed'
    end

    attr_reader :setup_store
  end

  class Lifecycle < BaseLifecycle
    include ActiveScaffold::Testing::RequestStore
  end

  test 'setup clears stale state before other setup hooks' do
    ActiveScaffold::Registry.cache(:test) { :stale }
    lifecycle = Lifecycle.new

    lifecycle.before_setup

    assert_empty lifecycle.setup_store
  end

  test 'teardown clears state even when another teardown hook raises' do
    ActiveScaffold::Registry.cache(:test) { :stale }

    assert_raises(RuntimeError) { Lifecycle.new.after_teardown }

    assert_nil RequestStore.store[:attr_Registry_cache]
  end
end
