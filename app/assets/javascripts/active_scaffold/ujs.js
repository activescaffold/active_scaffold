// ActiveScaffold 4.5 transport for jquery-ujs, rails-ujs and direct jQuery requests.
// Both paths share the same XHR tracking so field updates emit one lifecycle.
(function(global) {
  const ActiveScaffold = global.ActiveScaffold = global.ActiveScaffold || {};

  ActiveScaffold._initUjs = function($, requestEvents) {
    // Forward UJS events synchronously so existing ajax:* callbacks see the
    // updated UI. Transport callbacks cover detached elements and direct AJAX.
    const requests = new WeakMap();

    function sendRequest(xhr) {
      const request = requests.get(xhr);
      if (!request || request.sent) return;
      request.sent = true;
      request.events.send();
    }

    function requestOutcome(xhr, phase) {
      const request = requests.get(xhr);
      if (!request || request.outcome) return;
      request.outcome = phase;
      request.events.outcome(phase, xhr.status || 0, xhr.responseText ?? null);
    }

    function finishRequest(xhr, phase) {
      const request = requests.get(xhr);
      if (!request) return;
      if (phase) requestOutcome(xhr, phase);
      if (!request.outcome) return;
      requests.delete(xhr);
      request.events.complete();
    }

    function bindRequest(events, xhr, settings) {
      requests.set(xhr, {events});
      if (!events.before(settings)) {
        queueMicrotask(() => finishRequest(xhr, 'abort'));
        return false;
      }
      for (const [name, value] of Object.entries(events.detail.headers)) xhr.setRequestHeader(name, value);

      if (xhr.done) {
        // jQuery registers the UJS callbacks after beforeSend. Run the
        // fallback after those callbacks have had a chance to fire.
        xhr.done(() => queueMicrotask(() => finishRequest(xhr, 'success')));
        xhr.fail((_, status) => {
          const aborted = status === 'abort' || status === 'canceled';
          queueMicrotask(() => finishRequest(xhr, aborted ? 'abort' : 'error'));
        });
      } else {
        // rails-ujs uses a native XHR and may still veto it in ajax:send.
        let aborted = false;
        xhr.addEventListener('loadstart', () => sendRequest(xhr));
        xhr.addEventListener('abort', () => { aborted = true; });
        xhr.addEventListener('loadend', () => {
          const success = xhr.status >= 200 && xhr.status < 300;
          finishRequest(xhr, aborted ? 'abort' : success ? 'success' : 'error');
        });
        queueMicrotask(() => { if (!requests.get(xhr)?.sent) finishRequest(xhr, 'abort'); });
      }
      return true;
    }

    function appendParams(data, params) {
      if (data instanceof URLSearchParams) data = data.toString();
      if (!params.size) return data;
      if (data instanceof FormData) {
        const copy = new FormData();
        data.forEach((value, key) => copy.append(key, value));
        params.forEach((value, key) => copy.append(key, value));
        return copy;
      }
      const encoded = typeof data === 'string' ? data : $.param(data || {});
      return encoded ? encoded + '&' + params : params.toString();
    }

    function request(element, options) {
      if (element?.jquery) element = element[0];
      const {url, method, type, headers, responseType, dataType, beforeSend: callback, ...settings} = options;
      const events = requestEvents(element || document, method || type || 'GET', url, headers);
      const {detail} = events;
      if (!events.prepare()) {
        // Match a cancelled beforeSend without creating a transport.
        const cancelled = $.Deferred();
        const result = cancelled.promise({status: 0, statusText: 'canceled', abort() {}});
        cancelled.reject(result, 'canceled', 'canceled');
        return result;
      }
      const data = typeof settings.data === 'function' ? settings.data() : settings.data;
      settings.data = appendParams(data, detail.params);
      if (settings.data instanceof FormData) {
        settings.processData = false;
        settings.contentType = false;
      }
      return $.ajax({
        ...settings, url: detail.url, method: detail.method, dataType: responseType || dataType,
        beforeSend(xhr, settings) {
          if (!bindRequest(events, xhr, settings)) return false;
          if (callback && callback.call(this, xhr, settings) === false) return false;
          sendRequest(xhr);
        }
      });
    }

    // Both UJS drivers read the control synchronously between ajax:before
    // and ajax:beforeSend. Apply per-request overrides only for that interval.
    const preparing = new WeakMap();

    function prepareRemote(element) {
      preparing.get(element)?.();
      const form = element.matches('form');
      const attribute = form ? 'action' : element.matches('a') ? 'href' : 'data-url';
      const getData = $.rails.getData || $.data;
      const setData = $.rails.setData || $.data;
      const actionKey = 'ujs:submit-button-formaction';
      const action = form && getData(element, actionKey);
      const original = action || element.getAttribute(attribute);
      const method = (form && getData(element, 'ujs:submit-button-formmethod')) ||
        element.getAttribute(form ? 'method' : 'data-method') || 'GET';
      const events = requestEvents(element, method, original || location.href);
      const {detail} = events;
      const initialUrl = detail.url;
      if (!events.prepare()) return false;

      const restore = [];
      function override(name, value) {
        // jquery-ujs reads data-* from the jQuery cache, rails-ujs from the DOM.
        if (!$.rails.getData && name.startsWith('data-')) {
          const key = name.slice(5);
          const cached = $.data(element, key);
          $.data(element, key, value);
          restore.push(() => cached === undefined ? $.removeData(element, key) : $.data(element, key, cached));
        } else {
          const previous = element.getAttribute(name);
          element.setAttribute(name, value);
          restore.push(() => previous == null ? element.removeAttribute(name) : element.setAttribute(name, previous));
        }
      }

      const params = new URLSearchParams(detail.params);
      if (detail.url !== initialUrl) {
        const url = new URL(detail.url, document.baseURI);
        // rails-ujs drops the query string on GET forms.
        if (form && detail.method === 'GET') {
          url.searchParams.forEach((value, name) => params.append(name, value));
          url.search = '';
        }
        if (action) {
          // A submitter's formaction takes precedence over the form action.
          setData(element, actionKey, url.href);
          restore.push(() => {
            if (getData(element, actionKey) === url.href) setData(element, actionKey, action);
          });
        } else {
          override(attribute, url.href);
        }
      }
      if (form) {
        params.forEach((value, name) => {
          const input = document.createElement('input');
          input.type = 'hidden';
          input.name = name;
          input.value = value;
          element.appendChild(input);
          restore.push(() => input.remove());
        });
      } else if (params.size) {
        const existing = $.rails.getData ? element.getAttribute('data-params') : $(element).data('params');
        override('data-params', appendParams(existing, params));
      }

      function release() {
        if (preparing.get(element) !== release) return;
        preparing.delete(element);
        restore.forEach(undo => undo());
        return events;
      }
      preparing.set(element, release);
      // A later legacy listener can stop UJS before it creates an XHR.
      queueMicrotask(release);
      return true;
    }

    // Only bridge controls owned by ActiveScaffold. A nested link's event
    // also bubbles through its form, so match the actual source exactly.
    const remoteControls = '[data-as-request], form.as_form, a.as_action, a.as_sort, a.as_paginate, a.as_cancel, ' +
      'a.as-js-button, a.load-embedded, .active-scaffold select.action_group[data-remote="url"]';
    $(document).on('ajax:before', remoteControls, function(event) {
      if (this !== event.target) return;
      if (!prepareRemote(this)) {
        event.stopImmediatePropagation();
        return false;
      }
    });
    $(document).on('ajax:beforeSend', remoteControls, function(event, xhr, settings) {
      if (this !== event.target) return;
      if (Array.isArray(event.detail)) [xhr, settings] = event.detail;
      if (!xhr || !settings || requests.has(xhr)) return;
      const events = preparing.get(this)?.() || requestEvents(this, settings.type, settings.url);
      if (!bindRequest(events, xhr, settings)) {
        event.stopImmediatePropagation();
        return false;
      }
    });
    $(document).on('ajax:send', remoteControls, function(event, xhr) {
      if (xhr) sendRequest(xhr);
    });
    $(document).on('ajax:success', remoteControls, function(event, data, status, xhr) {
      requestOutcome(xhr || event.detail?.[2], 'success');
    });
    $(document).on('ajax:error', remoteControls, function(event, xhr) {
      xhr = event.detail?.[2] || xhr;
      // Status zero can be either an abort or a network failure. The
      // transport can distinguish them once the native abort event fires.
      if (xhr?.status) requestOutcome(xhr, 'error');
    });
    $(document).on('ajax:complete', remoteControls, function(event, xhr) {
      finishRequest(xhr || event.detail?.[0]);
    });

    // Field updates use a direct request but historically also fired UJS events.
    // The response can replace the original field or remove it entirely.
    function fieldEvents(element, form) {
      const currentField = () => form.find('#' + element.attr('id'));
      return {
        beforeSend(xhr, settings) {
          const source = $.rails === window.Rails ? element[0] : element;
          if (!$.rails.fire(source, 'ajax:beforeSend', [xhr, settings])) return false;
          element.trigger('ajax:send', xhr);
          return true;
        },
        success(data, status, xhr) {
          currentField().trigger('ajax:success', [data, status, xhr]);
        },
        error(xhr, status, error) {
          currentField().trigger('ajax:error', [xhr, status, error]);
        },
        complete(field, xhr, status) {
          (field.length ? field : form).trigger('ajax:complete', [xhr, status]);
        }
      };
    }

    return {request, fieldEvents};
  };
})(window);
