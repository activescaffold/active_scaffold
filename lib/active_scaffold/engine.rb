# frozen_string_literal: true

module ActiveScaffold
  class Engine < ::Rails::Engine
    initializer 'active_scaffold.action_controller' do
      ActiveSupport.on_load :action_controller do
        require 'active_scaffold/extensions/action_controller_rescueing'
        require 'active_scaffold/extensions/action_controller_rendering'
        prepend ActiveScaffold::ActionController
        include ActiveScaffold::ActionControllerRescuing
        include ActiveScaffold::Core
        include ActiveScaffold::RespondsToParent
        include ActiveScaffold::Helpers::ControllerHelpers
        include ActiveScaffold::ActiveRecordPermissions::ModelUserAccess::Controller
      end
    end

    config.after_initialize do
      require 'active_scaffold/extensions/routing_mapper'
      ActionDispatch::Routing::Mapper::Resources.include ActiveScaffold::Routing::MapperResources
      ActiveScaffold::Bridges.prepare_all
    end

    initializer 'active_scaffold.action_view' do
      ActiveSupport.on_load :action_view do
        require 'active_scaffold/extensions/action_view_rendering'
        require 'active_scaffold/extensions/name_option_for_datetime'
        include ActiveScaffold::RenderingHelper
        include ActiveScaffold::Helpers::ViewHelpers
        ActionView::LookupContext.prepend ActiveScaffold::LookupContext
        ActionView::Helpers::RenderingHelper.prepend ActiveScaffold::LookupContextRendering
        ActionView::Helpers::Tags::DateSelect.prepend ActiveScaffold::DateSelectExtension
      end
    end

    initializer 'active_scaffold.active_record' do
      ActiveSupport.on_load :active_record do
        require 'active_scaffold/extensions/to_label'
        require 'active_scaffold/extensions/unsaved_associated'
        require 'active_scaffold/extensions/unsaved_record'
        include ActiveScaffold::ActiveRecordPermissions::ModelUserAccess::Model
        prepend ActiveScaffold::ToLabel
        include ActiveScaffold::UnsavedAssociated
        include ActiveScaffold::UnsavedRecord

        ActiveRecord::Associations.module_eval do
          self::Association.include ActiveScaffold::Tableless::Association
          self::CollectionAssociation.include ActiveScaffold::Tableless::CollectionAssociation
          self::SingularAssociation.include ActiveScaffold::Tableless::SingularAssociation
        end

        ActiveRecord::ConnectionAdapters.module_eval do
          self::AbstractAdapter.include ActiveScaffold::ConnectionAdapters::AbstractAdapter
          if const_defined?(:PostgreSQLAdapter)
            self::PostgreSQLAdapter.include ActiveScaffold::ConnectionAdapters::PostgreSQLAdapter
          end
          if const_defined?(:SQLServerAdapter)
            self::SQLServerAdapter.include ActiveScaffold::ConnectionAdapters::SQLServerAdapter
          end
        end
      end
    end

    initializer 'active_scaffold.extensions' do
      require 'active_scaffold/extensions/ice_nine'
      require 'active_scaffold/extensions/localize'
      require 'active_scaffold/extensions/paginator_extensions'
      ::Paginator.prepend ActiveScaffold::Paginator
      ::Paginator::Page.prepend ActiveScaffold::Page
    end

    initializer 'active_scaffold.active_record_session_store', after: :load_config_initializers do |app|
      require 'active_scaffold/extensions/active_record_session_store'
      extension = ActiveScaffold::Extensions::ActiveRecordSessionStore
      ActiveScaffold::Core.prepend(extension::Core) if extension.affected?(app)
    end

    initializer 'active_scaffold.assets' do |app|
      if defined?(::Sprockets)
        # Tell sprockets where your assets are located
        app.config.assets.precompile += %w[active_scaffold/manifest.js]
      end
    end

    initializer 'active_scaffold.testing' do
      require 'active_scaffold/test_support/assert_embedded_load'

      ActiveSupport.on_load(:action_dispatch_integration_test) do
        include ActiveScaffold::TestSupport::AssertEmbeddedLoad
      end

      ActiveSupport.on_load(:action_controller_test_case) do
        prepend ActiveScaffold::Testing::RequestStore
        include ActiveScaffold::TestSupport::AssertEmbeddedLoad
      end

      if defined?(RSpec)
        RSpec.configure do |config|
          config.include ActiveScaffold::TestSupport::AssertEmbeddedLoad, type: :request
          config.include ActiveScaffold::TestSupport::AssertEmbeddedLoad, type: :controller
          config.prepend ActiveScaffold::Testing::RequestStore, type: :controller
        end
      end
    end

    config.after_initialize do
      if defined?(Propshaft)
        ActiveScaffold::Assets::JqueryUiThemeGenerator.generate_if_needed if ActiveScaffold.jquery_ui_included?
        ActiveScaffold::Assets::CssDepsGenerator.generate!
      end
    end

    # Make rake tasks available to the host app
    rake_tasks do
      # Load all rake tasks
      Dir[File.expand_path('../tasks/active_scaffold/**/*.rake', __dir__)].each { |f| load f }

      # Load the precompile hook
      load File.expand_path('railties/tasks.rake', __dir__)
    end
  end
end
