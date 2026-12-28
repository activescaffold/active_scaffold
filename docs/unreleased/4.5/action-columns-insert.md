# Insert action columns and layout groups

> Release documentation draft for ActiveScaffold 4.5.
> Removed from `active_scaffold-pages/_kb/api-action-columns.md` because it is
> absent from `4-4-stable`. Restore the `insert` section for 4.5.

`ActionColumns#insert(index, *values)` inserts columns or layout groups at a
specific position and returns the same `ActionColumns` object.

With the default single layout, positions are zero-based. Arrays are flattened,
string names become symbols, and duplicate column names are ignored. Columns
already present stay in their existing positions; `insert` does not move them.

```ruby
conf.create.columns = [:first_name, :last_name]
conf.create.columns.insert(1, :middle_name)
# first_name, middle_name, last_name
```

Subgroups support the same method:

```ruby
conf.create.columns.add_subgroup('Name') do |group|
  group.add :first_name, :last_name
  group.insert 1, :middle_name
end
```

With `layout = :multiple`, the index addresses layout groups. Each argument
becomes one group: an array creates a group containing several columns, a column
name creates a group containing that column, and an existing `ActionColumns`
object is inserted directly. Inserted groups receive the enclosing action.

```ruby
conf.create.columns = [:first_name, :last_name]
conf.create.columns.layout = :multiple
conf.create.columns.insert(1, [:address, :city])
conf.create.columns.insert(2, :notes)
```

This produces three layout groups: names, address and city, then notes.
At release, restore the website section with examples for both layout modes.
