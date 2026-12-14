# frozen_string_literal: true

module ActiveScaffold
  module TestSupport
    module Javascript
      module Ujs
        def self.asset
          asset = ENV.fetch('ACTIVE_SCAFFOLD_TEST_UJS', 'jquery_ujs')
          return asset if %w[jquery_ujs rails-ujs].include?(asset)

          raise ArgumentError, 'ACTIVE_SCAFFOLD_TEST_UJS must be jquery_ujs or rails-ujs'
        end
      end
    end
  end
end
