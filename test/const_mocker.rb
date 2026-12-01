# frozen_string_literal: true

class ConstMocker
  def initialize(const_name, parent = Object)
    @parent = parent
    @const_name = const_name
    @const_state = nil
    @const_state = @parent.const_defined?(@const_name, false) ? @parent.const_get(@const_name, false) : nil
  end

  def remove
    @parent.send :remove_const, @const_name if @parent.const_defined?(@const_name, false)
  end

  def declare
    remove
    @parent.const_set @const_name, Class.new
  end

  def restore
    remove
    @parent.const_set @const_name, @const_state if @const_state
  end

  def const
    @parent.const_get @const_name, false if @parent.const_defined?(@const_name, false)
  end

  def self.mock(const_name, parent = Object, &)
    cm = new(const_name, parent)
    yield(cm)
    true
  ensure
    cm.restore
  end
end
