# frozen_string_literal: true

module Embedded
  class CarsController < ApplicationController
    active_scaffold :car do |config|
      config.columns = [:model]
    end
  end
end
