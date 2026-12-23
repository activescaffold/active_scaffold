# JavaScript request events

Starting with ActiveScaffold 4.5, listen for `as:request:*` when an application
or plugin needs to follow scaffold requests across JavaScript transports.
These are native, bubbling `CustomEvent` events. Existing `ajax:*` handlers
continue to work with jQuery UJS and rails-ujs in 4.5.

## Lifecycle

| Event | When it fires |
| --- | --- |
| `as:request:before` | AS has prepared the request. Add headers or cancel it synchronously with `event.preventDefault()`. |
| `as:request:send` | The request is being dispatched. |
| `as:request:success` | The transport reports success. |
| `as:request:error` | The request fails, including HTTP errors and network failures. |
| `as:request:abort` | The request was cancelled or the transport was aborted. |
| `as:request:complete` | The request has finished, including after cancellation. |

Only `before` is cancelable. Each request ends with one outcome (success,
error or abort) followed by complete. Cancelling in `before` skips `send`.
A click that never starts a request, such as a declined confirmation or local
sort, produces no request events.

A successful HTTP response can render validation errors. Use the existing
`as:element_created`, `as:element_updated`, `as:element_removed` and
`as:action_success` hooks for changes to the UI. Request completion does
not wait for animations or additional requests started by a response.

## Event details

All events for one request share the same `event.detail` object. Concurrent
requests have separate objects, even when they originate from the same control.

| Property | Meaning |
| --- | --- |
| `element` | Original DOM element, or `document` for operations without a source control. |
| `method` | Uppercase HTTP method on the wire. A form using Rails' `_method` override may send POST. |
| `url` | Absolute request URL. |
| `headers` | Object for additional request headers. Set entries during `before`. |
| `status` | HTTP status, initially `null`, or zero when no HTTP response was received. |
| `responseText` | Raw response text when available, otherwise `null`. |

Treat the properties other than the additional headers as read-only.
Listen on `document` when a response may replace a row, close a form or
refresh the entire list. If the original element has been removed, subsequent
events start at the first connected fallback in this order — its scaffold
form, its scaffold, then `document`. Use `detail.element` to identify the
original control.

## Plugin controls

Use `as_element_attributes(:plugin_link, remote: true)` when building a remote
link or form. This helper adds `data-as-request="true"` so controls with custom
CSS classes receive the same lifecycle. For hand-written markup, add that
attribute alongside `data-remote="true"`. A plain jQuery AJAX call in a plugin
does not automatically emit scaffold request events.

UJS resolves the URL and serializes parameters before `as:request:before`.
Keep any preparation that changes the link or form before serialization in
`ajax:before` while using UJS.

## Migrating listeners

For example, cancel duplicate submissions of an application-specific form
and add a header to the first request.

```js
const pending = new WeakMap()

document.addEventListener("as:request:before", event => {
  const request = event.detail
  const form = request.element
  if (!form.matches?.("form.as_form.rename")) return
  if (pending.has(form)) {
    event.preventDefault()
    return
  }
  pending.set(form, request)
  request.headers["X-Form-Source"] = "rename"
})

document.addEventListener("as:request:complete", ({ detail }) => {
  if (pending.get(detail.element) === detail) pending.delete(detail.element)
})
```

With jQuery, read the same fields from the event instead of relying on
driver-specific positional arguments.

```js
jQuery(document).on("as:request:error", event => {
  const { method, status } = event.detail
  console.warn("Scaffold request failed", method, status)
})
```

Replace each application handler once. Listening for both families for the
same operation can run your code twice. Keep UJS-specific hooks for changing
serialized payloads or accessing the underlying XHR in 4.5.

The events cover scaffold remote links and forms, including custom actions,
as well as direct AS requests such as field updates, inline edits and list
reloads. Ordinary navigation, hidden-iframe uploads and unrelated requests
made by application code are outside this lifecycle.
