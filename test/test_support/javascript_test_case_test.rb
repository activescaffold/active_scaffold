# frozen_string_literal: true

require 'test_helper'
require 'active_scaffold/test_support/javascript'

class JavascriptTestCaseTest < ActiveScaffold::TestSupport::Javascript::TestCase
  def fixture_html
    '<div class="active-scaffold"><button id="fixture-button">Test</button></div>'
  end

  def test_default_fixture_html
    default_html = ActiveScaffold::TestSupport::Javascript::TestCase.instance_method(:fixture_html).bind_call(self)

    assert_equal '<div class="active-scaffold"></div>', default_html
  end

  def test_loads_active_scaffold_and_supports_dynamic_fixtures
    visit_javascript_fixture

    assert_javascript 'window.ActiveScaffold && document.querySelector("#fixture-button")'
    insert_fixture_html '<span id="inserted-fixture">Inserted</span>'
    assert_selector '#inserted-fixture', text: 'Inserted'
    execute_script <<~JS
      jQuery(document).on('as:element_updated', function(event) {
        event.target.dataset.eventReceived = 'true';
      });
    JS
    trigger_active_scaffold_event :element_updated, target: '#inserted-fixture'
    assert_selector '#inserted-fixture[data-event-received="true"]'
    assert_no_javascript_errors
  end

  def test_reset_clears_cookies_and_browser_storage
    visit_javascript_fixture
    execute_script <<~JS
      document.cookie = 'active_scaffold_test=value; path=/';
      localStorage.setItem('active_scaffold_test', 'value');
      sessionStorage.setItem('active_scaffold_test', 'value');
    JS
    assert_includes evaluate_script('document.cookie'), 'active_scaffold_test=value'
    assert_equal 'value', evaluate_script('localStorage.getItem("active_scaffold_test")')
    assert_equal 'value', evaluate_script('sessionStorage.getItem("active_scaffold_test")')

    Capybara.reset_sessions!
    visit_javascript_fixture

    assert_not_includes evaluate_script('document.cookie'), 'active_scaffold_test=value'
    assert_nil evaluate_script('localStorage.getItem("active_scaffold_test")')
    assert_nil evaluate_script('sessionStorage.getItem("active_scaffold_test")')
  end
end
