# Custom actions

> Release documentation draft for ActiveScaffold 4.5.
> At release, incorporate this API into
> `active_scaffold-pages/_kb/adding-custom-actions.md`.

Declare an action in the controller's ActiveScaffold configuration:

```ruby
config.custom_actions.add :rename,
                          type: :member,
                          submit_method: :patch,
                          columns: [:name],
                          permission: :rename,
                          title: 'Rename record' do |record, input|
  self.successful = record.update(name: input[:name])
end
```

Declare its routes as usual:

```ruby
resources :people, concerns: :active_scaffold do
  match :rename, on: :member, via: %i[get patch]
end
```

`type: :member` or `type: :collection` is required. The definition adds an
action link and generates a public controller action. Collection actions use
collection routes.

| Definition | Link | Behavior |
| --- | --- | --- |
| Columns and a non-GET `submit_method` | GET | Render a form; submit with `submit_method` |
| Columns and GET (the default) | GET | Run the optional block and display the columns as a show view |
| No columns and a non-GET `submit_method` | Submission verb | Execute the command |
| No columns and GET | GET | Run the optional block and render `view`, if configured |

`method` is accepted as an alias for `submit_method`; `submit_method` takes
priority. Supported methods are `get`, `post`, `put`, `patch`, and `delete`.
GET and HEAD requests to write actions never run the block. They render the
form or custom view, or the existing action confirmation page for a command.
Unexpected submission verbs return HTTP 405.

Action-link options such as `position`, `crud_type`, `label`, `confirm`,
`security_method`, `weight`, and `html_options` are forwarded to the link.
Without columns, an omitted `position` defaults to `false`. With columns, the
usual member/collection position defaults apply. `confirm` also applies to the
generated form submission.

The block executes in controller context. The block and the `do_<action>`
hook receive the same arguments.

| Action type | Form submission | Command or display |
| --- | --- | --- |
| Member | `record, input` | `record` |
| Collection | `input` | No arguments |

`record` is the authorized member record. Forms require `params[:record]` and
pass it as an `ActionController::Parameters` object named `input`. Commands and
display actions can access request parameters through `params`.

Columns do not automatically assign or save values. The block chooses which
input to use. For mass assignment, explicitly permit
the desired attributes. Set `self.successful = false` and add record errors to
report failure. Failed HTML form submissions render the form and errors;
JavaScript submissions use the existing action-link response to retain the
form and show errors. Successful writes use the usual action-link redirect or
JavaScript row/list refresh.

`permission` defaults to the action name. Record loading checks that permission
with the configured CRUD type; collection actions check model authorization.
The default CRUD type is `read` for GET, `delete` for DELETE, and `update` for
other verbs. An explicit `crud_type` overrides it.

By default, the list checks the same permission when displaying the link.
It hides denied collection links and disables denied member links. Define
`<action>_authorized?` on the controller or set `security_method` to control
link visibility. On a direct request, both the model permission and any
application-defined security method must allow the action.

`view` names a partial. For forms it replaces the body inside `base_form`; for
display actions it replaces the show content and receives `record` and
`columns` locals. Forms use the configured columns and submission method.

### Per-request columns and preparation

Set `@columns` to an array of column names or an `ActionColumns` instance to
override the columns for the current request. The override applies to forms,
show views, custom partials, and JSON and XML responses. The declaration still
determines whether the action has a form and which arguments it receives.

If the choice depends on the record, override the protected `prepare_<action>`
hook. It runs after authorization on GET, HEAD and submission, before the
action block or `do_<action>`. For member actions, `@record` is already loaded.
The same hook prepares the fields for a failed HTML submission.

```ruby
def prepare_rename
  @columns = %i[name legal_name] if @record.company?
  @headline = 'Choose a new name'
end
```

The default preparation hook does nothing. Call `super` if you want to retain
preparation from a parent controller. For setup specific to the initial page,
check `request.get? || request.head?` inside the hook.

If no record is needed, you can also set `@columns` in the public action
before calling `super`.

```ruby
def rename
  @columns = %i[name legal_name] if current_user.admin?
  super
end
```

### Execution and rendering

The protected `do_<action>` hook runs on submission, or on GET/HEAD for a
display action. Its default implementation runs the configured block.
You can implement a write entirely in this hook without supplying a block.
If a write has neither a block nor an override, submission raises a
`RuntimeError`. Display actions can omit both.

```ruby
def prepare_rename
  @body_partial = 'rename_fields'
  @custom_action_form_options = {multipart: true, submit_text: 'Rename'}
end

def do_rename(record, input)
  self.successful = record.update(name: input[:name])
end
```

Call `super` in `do_<action>` to run a configured block as part of your override.
The view helper `custom_action_form_options` can also be overridden in
an application helper to customize the locals supplied to `base_form`.
The shared `custom_action_respond_to_*` methods
render initial content; `custom_action_result_respond_to_*` handle writes.

Inspect definitions with `config.custom_actions[:rename]`, iterate with
`config.custom_actions.each`, or use `custom_action_config(:rename)` in a
controller or view. Definitions expose `columns`, `submit_method`, `block`,
`link`, `permission`, `title`, `description`, `view`, and `destructive`, along
with `form?` and `security_options`. `destructive` defaults to true for non-GET
actions and can be overridden. These metadata are available for extensions;
this API does not itself register MCP tools or request MCP consent.
