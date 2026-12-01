# Pagination for API and other non-HTML formats

> Release documentation draft for ActiveScaffold 4.5.
> Removed from `active_scaffold-pages/_kb/api-list.md` because it is absent from
> `4-4-stable`. Restore the `api_pagination` section for 4.5.

`api_pagination` applies the configured list pagination to API and other non-HTML
formats. HTML and JavaScript pagination retain their existing behavior.

Enable it globally in an initializer before controllers are loaded:

```ruby
ActiveScaffold::Config::List.api_pagination = true
```

Or enable it on an individual scaffold:

```ruby
active_scaffold do |conf|
  conf.list.api_pagination = true
  conf.list.pagination = true
  conf.list.per_page = 25
end
```

Requests use the existing `page` and `limit` parameters, for example
`GET /people.json?page=2&limit=25`. The response body keeps its usual format;
pagination does not wrap it in a metadata object.

API responses using the standard API responder include:

- `X-Total-Count`: total matching records, before selecting the requested page.
- `X-Total-Pages`: total pages for the configured page size.

The headers require `api_pagination` to be enabled and a finite paginator. They
are omitted for `pagination = :infinite`, where totals are not calculated.
Setting `pagination = false` still disables pagination, even if `api_pagination`
is enabled. Custom responders must arrange their own metadata if they bypass
the standard API responder.

The current global default is `nil`, which resolves to `false` and emits a
configuration deprecation warning. Set the global value explicitly to `true`
to adopt pagination or `false` to retain unpaginated API responses and silence
the warning. The default is planned to become `true` in the next version;
it has not changed in the current implementation.

At release, restore the website section, verify the default and version wording,
and retain the header names and infinite-pagination exception.
