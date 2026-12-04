# frozen_string_literal: true

module ActiveScaffold
  module Testing
    # Controller tests bypass the Rack middleware that normally clears RequestStore.
    module RequestStore
      def before_setup
        ActiveScaffold::Registry.clear_request_store
        super
      end

      def after_teardown
        super
      ensure
        ActiveScaffold::Registry.clear_request_store
      end

      def process(...)
        ActiveScaffold::Registry.clear_request_store
        super
      ensure
        ActiveScaffold::Registry.clear_request_store
      end
    end
  end
end
