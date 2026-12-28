# frozen_string_literal: true

module ActiveScaffold
  module Version
    MAJOR = 4
    MINOR = 5
    PATCH = 0
    FIX = 'dev'

    STRING = [MAJOR, MINOR, PATCH, FIX].compact.join('.')
  end
end
