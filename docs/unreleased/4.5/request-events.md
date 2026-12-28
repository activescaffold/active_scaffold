# JavaScript request events

Starting with ActiveScaffold 4.5, listen for `as:request:*` when an application
or plugin needs to follow scaffold requests across JavaScript transports.
These are native, bubbling `CustomEvent` events. Existing `ajax:*` handlers
continue to work with jQuery UJS and rails-ujs in 4.5.

## Lifecycle

| ActiveScaffold event | UJS equivalent | When to use it |
| --- | --- | --- |
| `as:request:prepare` | `ajax:before` | Change the URL, add parameters or edit form fields before serialization. |
| `as:request:before` | `ajax:beforeSend` | Inspect the prepared URL, add headers or veto the request. |
| `as:request:send` | `ajax:send` | Show a spinner or disable controls when dispatch starts. |
| `as:request:success` | `ajax:success` | Handle a successful response. |
| `as:request:error` | `ajax:error` | Handle HTTP errors or network failures. |
| `as:request:abort` | — | Handle cancellation during `before` or an aborted transport. |
| `as:request:complete` | `ajax:complete` | Clean up after success, error or abort. |

The two early events each fire once. UJS reads the control and builds the
request between them. Call `event.preventDefault()` synchronously in either
hook to stop the request.

- Cancelling `prepare` ends the interaction there. A local sort, for example,
  needs no network request or cleanup. A declined confirmation happens even
  earlier and produces no request events.
- Cancelling `before` skips `send` and emits `abort`, then `complete`.
- After `send`, expect one outcome followed by `complete`.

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
| `url` | Initial absolute URL. Assign a relative or absolute URL during `prepare`. By `before` this holds the prepared absolute URL. |
| `params` | A fresh `URLSearchParams` for extra parameters. Append values during `prepare`. Existing fields and request data are sent separately. |
| `headers` | Object for additional request headers. Set entries during `prepare` or `before`. |
| `status` | HTTP status, initially `null`, or zero when no HTTP response was received. |
| `responseText` | Raw response text when available, otherwise `null`. |

Treat other properties as read-only. Changes to `url` and `params` apply only to this request.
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

## Direct requests from plugins

Use `ActiveScaffold.request(element, options)` to participate in the same
lifecycle when a plugin starts its own request. Pass a DOM element, a jQuery
object wrapping it, or `document` when there is no source control.

```js
await ActiveScaffold.request(button, {
  url: button.dataset.url,
  method: "POST",
  data: { ids: selectedIds },
  responseType: "script"
})
```

- Supply `url`. The default `method` is `GET`. Use `headers` for additional headers.
- `data` accepts a plain object, an encoded string, `URLSearchParams` or
  `FormData` (for a request with a body). Pass a function returning one of
  these to read fields after `prepare`.
- Use `responseType` to request `json`, `html`, `text` or `script`. Choose
  `script` for a trusted JavaScript response that should execute. In 4.5,
  jQuery infers the type from the response when omitted.
- The result supports `await`, `.then()` and `.abort()`. It resolves with the
  response data and rejects on failure or cancellation. Use the events for
  status and cleanup. jQuery-specific options and jqXHR methods are
  implementation details of 4.5.

Direct requests emit `as:request:*` without requiring UJS. Existing field
updates still fire their legacy events. AS does not synthesize UJS events
for arbitrary plugin calls.

## Migrating listeners

Move URL and parameter changes to `prepare`, even if a jQuery UJS handler
previously changed `settings.url` during `ajax:beforeSend`. By that point
rails-ujs has already opened the XHR.

```js
document.addEventListener("as:request:prepare", ({ detail }) => {
  if (!detail.element.matches?.("a.batch")) return
  detail.url = "/people/batch"
  for (const id of selectedIds) detail.params.append("ids[]", id)
})
```

Use `before` to cancel duplicate submissions and add a header to the first request.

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
same operation can run your code twice. The native events expose the fields
above. Code that accesses the underlying XHR directly remains transport-specific.

The events cover scaffold remote links and forms, including custom actions,
as well as direct AS requests such as field updates, inline edits and list
reloads. Ordinary navigation, hidden-iframe uploads and unrelated requests
made by application code are outside this lifecycle.
