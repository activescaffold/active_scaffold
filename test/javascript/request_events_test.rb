# frozen_string_literal: true

require 'test_helper'
require 'active_scaffold/test_support/javascript'

class JavascriptRequestEventsTest < ActiveScaffold::TestSupport::Javascript::TestCase
  teardown do
    assert_no_javascript_errors
  end

  test 'native and jQuery listeners receive the same request alongside legacy events' do
    visit_javascript_fixture '<a class="as_paginate" href="/request_probe" data-remote="true">Page</a>'
    observe_requests
    execute_script <<~JS
      document.querySelector('a').addEventListener('as:request:before', event => {
        event.detail.headers['X-AS-Test'] = 'from listener';
      });
      window.legacy = [];
      jQuery(document).on('ajax:beforeSend ajax:send ajax:success ajax:complete', e => legacy.push(e.type));
      jQuery(document).on('as:request:complete', 'a', e => window.jqueryDetail = e.detail);
    JS
    click_link 'Page'

    assert_phases %w[before send success complete]
    assert_equal %w[ajax:beforeSend ajax:send ajax:success ajax:complete], evaluate_script('legacy')
    assert_javascript 'events.every(e => e instanceof CustomEvent && e.bubbles && e.detail === jqueryDetail)'
    assert_javascript 'events.every(e => e.target === e.detail.element)'
    assert_equal [true, false, false, false], evaluate_script('events.map(e => e.cancelable)')
    assert_equal ['GET', '/request_probe', 200, 'from listener'],
                 evaluate_script('[jqueryDetail.method, new URL(jqueryDetail.url).pathname, jqueryDetail.status, jqueryDetail.responseText]')
  end

  test 'plugin links participate once and release the form when the link is removed' do
    visit_javascript_fixture <<~HTML
      <form class="as_form" id="plugin-form" data-loading="true">
        <input id="field">
        <a class="dup" href="/request_probe" data-remote="true" data-as-request="true">Duplicate</a>
      </form>
    HTML
    observe_requests
    execute_script <<~JS
      document.addEventListener('as:request:send', () => {
        window.disabledWhileSending = document.querySelector('#field').disabled;
        document.querySelector('.dup').remove();
      });
    JS

    click_link 'Duplicate'
    assert_phases %w[before send success complete]
    assert_javascript 'disabledWhileSending'
    assert_javascript 'events.at(-1).target.id === "plugin-form" && events.at(-1).detail.element.matches(".dup")'
    assert_selector '#field:enabled'
  end

  test 'form handlers and TinyMCE respond to native events without requiring UJS events' do
    visit_javascript_fixture <<~HTML
      <form class="as_form" id="edit-form" data-loading="true">
        <textarea id="notes" class="mceEditor"></textarea>
      </form>
    HTML
    execute_script 'window.tinymce = { init(options) { window.initializedEditor = options.selector; } }'
    execute_script File.read(File.expand_path('../../app/assets/javascripts/active_scaffold/tiny_mce_bridge.js', __dir__))
    execute_script <<~JS
      const form = document.querySelector('#edit-form');
      const detail = {element: form};
      window.dispatchPhase = phase => form.dispatchEvent(new CustomEvent('as:request:' + phase, {bubbles: true, detail}));
      dispatchPhase('send');
    JS
    assert_selector '#notes:disabled'
    execute_script "dispatchPhase('complete')"
    assert_selector '#notes:enabled'
    assert_equal '#notes', evaluate_script('initializedEditor')
  end

  test 'HTTP errors finish once and unrelated UJS controls are ignored' do
    visit_javascript_fixture <<~HTML
      <div class="active-scaffold">
        <a href="/request_probe" data-remote="true">Other</a>
        <a class="as-js-button" href="/request_probe?error" data-remote="true">Fail</a>
      </div>
    HTML
    observe_requests
    execute_script <<~JS
      jQuery(document).on('ajax:complete', () => document.body.dataset.legacy = 'complete');
    JS
    click_link 'Other'
    assert_selector 'body[data-legacy=complete]'
    assert_empty evaluate_script('events.map(e => e.type)')

    click_link 'Fail'
    assert_phases %w[before send error complete]
    assert_equal 422, evaluate_script('events.at(-1).detail.status')
  end

  test 'aborting an in-flight request emits abort and complete without error' do
    visit_javascript_fixture '<a class="as-js-button" href="/request_probe" data-remote="true">Abort</a>'
    observe_requests
    execute_script <<~JS
      jQuery(document).one('ajax:send', (event, xhr) => {
        const transport = xhr || event.detail[0];
        queueMicrotask(() => transport.abort());
      });
    JS

    click_link 'Abort'
    assert_phases %w[before send abort complete]
    assert_equal 0, evaluate_script('events.at(-1).detail.status')
  end

  test 'a cancelled custom command can be retried and completion survives row replacement' do
    person = Person.create!(first_name: 'Alice', last_name: 'Example')
    visit '/custom_action_people'
    assert_selector 'a.activate'
    observe_requests
    execute_script <<~JS
      document.addEventListener('as:request:before', event => event.preventDefault(), { once: true });
    JS

    find('a.activate', match: :first).click
    assert_phases %w[before abort complete]
    assert_selector 'a.activate:not(.disabled)'
    assert_equal 'Alice', person.reload.first_name

    execute_script 'events.length = 0'
    find('a.activate', match: :first).click
    assert_phases %w[before send success complete]
    assert_equal 'Activated', person.reload.first_name
    assert_javascript 'events.every(e => e.detail === events[0].detail)'
    assert_javascript 'events[0].detail.element.matches("a.activate") && !events[0].detail.element.isConnected'
    assert_equal 'POST', evaluate_script('events[0].detail.method')
  end

  test 'cancelling a form leaves it usable and resubmission reports the original form' do
    Person.create!(first_name: 'Alice', last_name: 'Example')
    visit '/custom_action_people'
    observe_requests
    execute_script <<~JS
      jQuery(document).one('ajax:success', 'a.rename', () => {
        window.panelVisibleOnLegacySuccess = !!document.querySelector('form.rename');
      });
    JS
    accept_confirm { find('a.rename', match: :first).click }
    assert_phases %w[before send success complete]
    assert_javascript 'panelVisibleOnLegacySuccess'
    assert_selector 'form.rename'
    execute_script <<~JS
      events.length = 0;
      jQuery('form.rename').one('as:request:before', event => event.preventDefault());
    JS
    find('form.rename [name="record[first_name]"]').set('Changed')
    accept_confirm { find('form.rename [type=submit]').click }
    assert_phases %w[before abort complete]
    assert_selector 'form.rename input[type=submit]:enabled'
    execute_script 'events.length = 0'
    accept_confirm { find('form.rename [type=submit]').click }
    assert_phases %w[before send success complete]
    assert_javascript 'events.at(-1).detail.element.matches("form.rename")'
    assert_selector 'tbody.records', text: 'Changed'
  end

  test 'a direct field update emits one lifecycle alongside its legacy events' do
    visit_javascript_fixture <<~HTML
      <form class="as_form" id="test-form" data-loading="true">
        <input id="source" class="update_form" data-update_url="/request_probe">
      </form>
    HTML
    observe_requests
    execute_script <<~JS
      window.legacy = [];
      jQuery('#source').on('ajax:beforeSend ajax:send ajax:success ajax:complete', e => legacy.push(e.type)).trigger('change');
    JS
    assert_phases %w[before send success complete]
    assert_equal %w[ajax:beforeSend ajax:send ajax:success ajax:complete], evaluate_script('legacy')
    assert_javascript 'events.every(e => e.target.id === "source")'
    assert_selector '#source:enabled'
  end

  test 'concurrent direct requests keep separate lifecycles' do
    visit_javascript_fixture
    observe_requests
    execute_script <<~JS
      ActiveScaffold.reload('/request_probe');
      ActiveScaffold.reload('/request_probe?error');
    JS
    assert_selector 'body[data-completed="2"]'
    assert_javascript 'events.every(e => e.target === document)'
    assert_javascript 'events[0].detail !== events[2].detail'
    assert_equal [%w[before send success complete], %w[before send error complete]], evaluate_script(<<~JS)
      [events[0].detail, events[2].detail].map(detail =>
        events.filter(e => e.detail === detail).map(e => e.type.split(':').pop()))
    JS
  end

  private

  def observe_requests
    assert_selector 'html' do
      evaluate_script('!!(window.ActiveScaffold && window.jQuery && !ActiveScaffold.config.deferInitialSetup)')
    end
    execute_script <<~JS
      window.events = [];
      for (const phase of ['before', 'send', 'success', 'error', 'abort', 'complete']) {
        document.addEventListener('as:request:' + phase, event => {
          events.push(event);
          if (phase === 'complete') document.body.dataset.completed = events.filter(e => e.type === event.type).length;
        });
      }
    JS
  end

  def assert_phases(phases)
    assert_selector 'html' do
      evaluate_script("events.some(e => e.type === 'as:request:complete')")
    end
    assert_equal phases, evaluate_script("events.map(e => e.type.split(':').pop())")
  end
end
