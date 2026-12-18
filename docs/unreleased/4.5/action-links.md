# Action link authorization and list labels

> Release documentation draft for ActiveScaffold 4.5. Update the action link,
> custom action and list column documentation at release.

## Authorize member actions

When a controller uses `process_action_link_action` to handle a write, ActiveScaffold
loads and authorizes the member record, then checks the action link's security
method before running the block. This check also applies to direct submissions.
A denial raises `ActiveScaffold::ActionNotAllowed`. GET and HEAD requests to this
helper follow the confirmation path and never run the block.

Set `security_method` on the link or define the conventional
`<action>_authorized?` controller method. For example, an archive link can use:

```ruby
protected

def archive_authorized?(record = nil)
  record.present? && !record.archived? && current_user.can_archive?(record)
end
```

The method receives the member record when available. It is called without
arguments for collection actions and when no record is available. If an existing
member check takes no arguments, update it to accept the record. A method can
return a boolean or an array such as `[false, 'Already archived']`. The first
element controls access and the view can display the reason.

For actions declared with `config.custom_actions.add`, see
[custom action permissions](custom_actions.md).

## Links on association columns

An automatically generated association link checks permission on the associated
record, or on its class for a collection or missing record. Creating an
association also requires permission to update that column on the parent.

A custom link on the same column uses the usual action link checks on the
row record. For example, on a people list:

```ruby
active_scaffold do |config|
  config.columns[:company].set_link :show, security_method: :show_person?
  config.columns[:company].empty_field_text = 'No company'
end
```

Here `show_person?` receives the person. Without a security method, the view
checks the person's permission for the action and CRUD type. If a custom
action accesses the company, authorize that access in the action itself.

For a blank link label, the list uses the column's `empty_field_text`, falling
back to `config.list.empty_field_text` (default `'-'`). The boolean value
`false` is preserved.
