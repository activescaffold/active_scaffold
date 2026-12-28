# frozen_string_literal: true

module Embedded
  class PeopleController < ApplicationController
    active_scaffold :person do |config|
      config.columns = [:first_name]
    end
  end
end
