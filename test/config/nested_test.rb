# frozen_string_literal: true

require 'test_helper'

module Config
  class NestedTest < ActiveSupport::TestCase
    class ModelStubsController < ApplicationController
      include ActiveScaffold::Core

      active_scaffold
    end

    def setup
      @config = ActiveScaffold::Config::Core.new(:model_stub)
    end

    def test_default_options
      assert @config.nested.shallow_delete
      assert_equal 'Add existing Model stub', @config.nested.label
      assert_empty @config.nested.allowed_scopes
    end

    def test_allowed_scopes_are_not_shared_between_configurations
      @config.nested.allowed_scopes.add('recent')

      assert_empty ActiveScaffold::Config::Core.new(:model_stub).nested.allowed_scopes
    end

    def test_add_scoped_link_registers_scope_in_its_action_group
      ModelStubsController.stubs(:active_scaffold_config).returns(@config)
      config = @config
      ModelStubsController.class_eval do
        config.configure { nested.add_scoped_link :recent, action_group: 'member.scopes' }
      end

      assert_equal Set['recent'], @config.nested.allowed_scopes
      assert_equal :recent, @config.action_links.member.scopes['index'].parameters[:named_scope]
    end

    def test_label
      label = 'nested monkeys'
      @config.nested.label = label
      assert_equal label, @config.nested.label
      I18n.backend.store_translations :en, active_scaffold: {test_create_model: 'Add new %<model>s'}
      @config.nested.label = :test_create_model
      assert_equal 'Add new Model stub', @config.nested.label
    end

    def test_shallow_delete
      @config.nested.shallow_delete = true
      assert @config.nested.shallow_delete
    end

    def test_add_link
      assert_raises(ArgumentError) { @config.nested.add_link :assoc_1 }
      config = @config
      ModelStubsController.class_eval do
        config.configure { nested.add_link :other_models }
      end
      link = @config.action_links['index']
      assert_equal 'ModelStubs', link.label
      assert_equal 'index', link.action
      assert_equal :after, link.position
      assert_not link.page?
      assert_not link.popup?
      assert_not link.confirm?
      assert link.inline?
      assert link.refresh_on_close
      assert_equal :other_models, link.parameters[:association]
      assert_equal :get, link.method
      assert_equal :member, link.type
      assert_equal :read, link.crud_type
      assert_equal :nested_authorized?, link.security_method
    end

    def test_add_new_link
      assert_raises(ArgumentError) { @config.nested.add_new_link :assoc_1 }
      config = @config
      ModelStubsController.class_eval do
        config.configure { nested.add_new_link :other_models }
      end
      link = @config.action_links['new']
      assert_equal 'Add Model stub', link.label
      assert_equal 'new', link.action
      assert_equal :after, link.position
      assert_not link.page?
      assert_not link.popup?
      assert_not link.confirm?
      assert link.inline?
      assert_not link.refresh_on_close
      assert_equal :other_models, link.parameters[:association]
      assert_equal 'config/nested_test/model_stubs', link.parameters[:parent_controller]
      assert_equal :get, link.method
      assert_equal :member, link.type
      assert_equal :read, link.crud_type
      assert_equal :nested_authorized?, link.security_method
    end

    def test_add_scoped_link
      config = @config
      ModelStubsController.stubs(:active_scaffold_config).returns(@config)
      ModelStubsController.class_eval do
        config.configure { nested.add_scoped_link :a_is_defined }
      end
      link = @config.action_links['index']
      assert_equal 'A Is Defined', link.label
      assert_equal 'index', link.action
      assert_equal :after, link.position
      assert_not link.page?
      assert_not link.popup?
      assert_not link.confirm?
      assert link.inline?
      assert_equal :a_is_defined, link.parameters[:named_scope]
      assert_equal :get, link.method
      assert_equal :member, link.type
      assert_equal :read, link.crud_type
      assert_equal 'config/nested_test/model_stubs', link.controller
    end
  end
end
