# frozen_string_literal: true

module ActiveScaffold::DataStructures
  class CustomActions
    include Enumerable

    def initialize(core)
      @core = core
      @actions = {}
    end

    def add(name, **settings, &)
      name = name.to_sym
      raise ArgumentError, "Custom action #{name} is already defined" if @actions.key?(name)
      raise ArgumentError, "Action link #{name} is already defined" if @core.action_links[name]

      action = CustomAction.new(@core, name, settings, &)
      @core.action_links.add(action.link)
      @actions[name] = action
    end

    def [](name)
      @actions[name.to_sym]
    end

    def each(&)
      @actions.each_value(&)
    end
  end
end
