# Dynamic list filters

> Draft for active_scaffold.eu. Applies to unreleased ActiveScaffold 4.5.
> Not yet documented in the website repository; update `_kb/api-filter.md` and
> the filters section of `_kb/api-list.md` at release.

Set `filter.options` to a helper method name or a proc evaluated in the view context.
Return an array of `[label, value]` pairs (including numeric IDs), or `FilterOption` objects.
Both links and select filters use these options without changing the shared configuration.

```ruby
conf.list.filters.add(:company) do |filter|
  filter.type = :select
  filter.add :all, label: 'All companies', conditions: {}
  filter.options = :company_filter_options
  filter.conditions = :company_filter_conditions
end

# In a helper:
def company_filter_options
  current_user.companies.order(:name).pluck(:name, :id)
end

# In the controller (may be private):
def company_filter_conditions(value)
  {company_id: current_user.companies.find(value).id}
end
```

The proc equivalents are `filter.options = -> { company_filter_options }` and
`filter.conditions = ->(value) { company_filter_conditions(value) }`. Conditions
run in the controller context, receive the selected URL value, and return conditions
accepted by `where`, such as a hash or an SQL array with bind values. Validate the
value and its permissions here: dynamic selections are not checked against the view's
options. Option security methods control rendering; use the filter's `security_method`
for the whole filter or enforce value-specific authorization in the conditions callback.

Static options added with `filter.add` retain their own conditions and security methods
and appear before the dynamic options. Use distinct values for static and dynamic options.
The first static option remains the default. For a fully dynamic filter, configure
`options` before assigning `default_option`; without a default, no condition is applied
until a value is selected. Dynamic defaults must match a value returned by the options
source. Applied-filter messages use the dynamic option's label when available.
