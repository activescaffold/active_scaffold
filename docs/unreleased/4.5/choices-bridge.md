# Choices.js form and search controls

> Release documentation draft for ActiveScaffold 4.5.
> Removed from `active_scaffold-pages/_kb/form_ui-types.md` (`choices`)
> and `_kb/search_ui-types.md` (`choices` and `multi_choices`) because it is
> absent from `4-4-stable`. Restore these sections for 4.5.

The Choices bridge is enabled by default and adds select controls enhanced by
Choices.js. ActiveScaffold supplies the bridge, but applications must load the
Choices.js JavaScript and stylesheet themselves.

```ruby
conf.columns[:skill].form_ui = :choices, {include_blank: 'Select a skill'}
conf.columns[:roles].form_ui = :choices
conf.columns[:skill].search_ui = :choices
conf.columns[:roles].search_ui = :multi_choices
```

`:choices` accepts the same columns and UI options as `:select`. Collection
associations use multiple selects in forms. Search supports `:choices` and
`:multi_choices`, with the latter selecting multiple values. Both search types
support the existing human-readable condition messages.

With Rails importmap, pin the library:

```sh
bin/importmap pin choices.js
```

Then expose its constructor before ActiveScaffold setup runs:

```javascript
import Choices from 'choices.js'

window.Choices = Choices
```

Load `public/assets/styles/choices.min.css` from the same Choices.js version,
through the application's asset pipeline or a versioned CDN URL. Importmap
handles JavaScript; it does not install the stylesheet.

Configure options passed to every Choices instance in an initializer:

```ruby
ActiveScaffold.js_config[:choices_options] = {removeItemButton: true}
```

The bridge initializes `select.as-choices` elements, including controls added
through AJAX. Existing instances are refreshed where supported, otherwise
recreated. Without `window.Choices`, initialization is skipped.

To disable the bridge:

```ruby
ActiveScaffold.exclude_bridges |= [:choices]
```

Disabling it also removes the bridge's Ruby UI helpers. Applications must stop
configuring these UI types or provide equivalent helpers themselves.

At release, restore the setup instructions and examples in the existing form
and search UI reference pages. No additional feature page is needed.
