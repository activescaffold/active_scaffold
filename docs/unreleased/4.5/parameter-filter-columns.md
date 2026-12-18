# Choose URL parameter filter columns per request

> Release documentation draft for ActiveScaffold 4.5.
> Removed from `active_scaffold-pages/_kb/api-core.md` because it is absent from
> `4-4-stable`. Restore the `parameter_filter_columns` section and its link from
> `conditions_from_params_allowed_columns` for 4.5.

See [Upgrading to 4.5](../../../README.md#upgrading-to-45) for the new URL
filter defaults. The protected controller method `parameter_filter_columns`
lets you choose filterable database columns for the current request. It
returns a hash mapping string column names to database column objects.

The default implementation applies `conditions_from_params_allowed_columns`
and `conditions_from_params_excluded_columns`. Call `super` and narrow its result
to preserve those settings:

```ruby
active_scaffold do |conf|
  conf.conditions_from_params_allowed_columns = %i[name salary]
end

protected

def parameter_filter_columns
  columns = super
  current_user&.can_view_salaries? ? columns : columns.except('salary')
end
```

In 4.5, the allowed list defaults to `[]`. This disables parameter filtering
before the hook is called, so configure an explicit nonempty allowed list for
controllers using the hook. Exclusions take precedence over allowances. A hook
that narrows `super` cannot restore columns excluded by either list.

This controls filtering through top-level URL parameters; it does not configure
list display columns or the separate named list filters.

At release, restore the per-request example and coordinate it with the
migration instructions for the new empty allowlist default.
