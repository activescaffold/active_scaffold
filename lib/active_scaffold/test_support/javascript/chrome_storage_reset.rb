# frozen_string_literal: true

module ActiveScaffold
  module TestSupport
    module Javascript
      # Capybara 3.40 uses a wildcard origin that Chrome 158 no longer accepts.
      # The JavaScript fixture application uses a single origin.
      # Remove after upgrading to a Capybara release that fixes:
      # https://github.com/teamcapybara/capybara/issues/2865
      module ChromeStorageReset
        private

        def execute_cdp(command, params = {})
          return super unless command == 'Storage.clearDataForOrigin' && params[:origin] == '*'

          types = params.fetch(:storageTypes).split(',')
          super('Network.clearBrowserCookies') if types.delete('cookies')
          return if types.empty?

          origin = Capybara.current_session.server.base_url
          super(command, params.merge(origin: origin, storageTypes: types.join(',')))
        end
      end
    end
  end
end

if Gem.loaded_specs.fetch('capybara').version == Gem::Version.new('3.40.0')
  Capybara::Selenium::Driver::ChromeDriver.prepend(ActiveScaffold::TestSupport::Javascript::ChromeStorageReset)
end
