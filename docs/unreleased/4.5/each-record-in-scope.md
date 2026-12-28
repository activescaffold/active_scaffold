# Iterate over a filtered list in batches

> Release documentation draft for ActiveScaffold 4.5. Add to the list API.

Use the protected controller method `each_record_in_scope` to process all
records matching the current search and list filters, across pages. It yields
one record at a time and loads records in batches through Active Record's
`find_each`. Use `each_record_in_page` to process only the displayed page.

For example, to write matching records to a CSV stream in descending ID order:

```ruby
protected

def export_rows(csv)
  each_record_in_scope(batch_size: 500, cursor: :id, order: :desc) do |record|
    csv << [record.id, record.name]
  end
end
```

In 4.5, iteration follows the batch cursor order, even when the user has sorted
the list by another column. By default, Active Record uses the primary key in
ascending order. The `order` option sets the direction for the cursor columns.

ActiveScaffold forwards keyword arguments to `find_each`. For a non-unique
cursor such as `created_at`, include a unique tie-breaker, for example
`cursor: [:created_at, :id], order: [:asc, :asc]`. Choose columns whose values
stay fixed during iteration to avoid skipping or repeating records.
