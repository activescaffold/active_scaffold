# Documentation drafts for ActiveScaffold 4.5

Collect documentation for new and changed behavior here while 4.5 is unreleased.
These files are publication drafts; active_scaffold.eu remains the published API documentation.
Keep each topic in a separate Markdown file and update it when its implementation changes.

At release, reconcile these drafts with the existing website documentation and publish the
relevant additions and corrections. Remove a draft once its content has been incorporated.
Keep installation and migration instructions in the project README, and release notes in
CHANGELOG.rdoc. Method and module reference documentation can also be added through RDoc.

## Feature documentation inventory

Reviewed against the Unreleased changelog and the local `active_scaffold-pages`
repository on 2026-12-01. Website status refers to repository content, not a
verified deployment.

| Feature | Release draft | Website repository status |
| --- | --- | --- |
| API pagination and total headers | [API pagination](api-pagination.md) | Removed until 4.5: `_kb/api-list.md`, `api_pagination` |
| Insert action columns and layout groups | [ActionColumns#insert](action-columns-insert.md) | Removed until 4.5: `_kb/api-action-columns.md`, `insert` |
| Choices.js bridge | [Choices bridge](choices-bridge.md) | Removed until 4.5: `_kb/form_ui-types.md` and `_kb/search_ui-types.md` |
| Dynamic list filter options and conditions | [Dynamic filters](dynamic-list-filters.md) | Missing: extend `_kb/api-filter.md` and `_kb/api-list.md` |
| Per-request URL filter column hook | [parameter_filter_columns](parameter-filter-columns.md) | Removed until 4.5: `_kb/api-core.md`, marked v4.5+ |

The first three are the new features identified in the changelog. Dynamic
filters are also new. The parameter-filter hook is a smaller public extension
point within the URL-filtering changes. The other Unreleased items are fixes,
internal or compatibility changes, removals, and migrations; they do not need
new feature pages. Features already documented for 4.4.x remain existing features
even when 4.5 removes their compatibility paths.

API pagination, `ActionColumns#insert`, Choices.js, and `parameter_filter_columns`
were checked against the local `4-4-stable` branch and are absent there. Their
website sections were removed on 2026-12-01 to avoid documenting unreleased APIs.
Restore them from these drafts at the 4.5 release in the indicated website pages.
Dynamic filters have not yet been added to the website.

## Existing website documentation to review at release

- API association exports were introduced in 4.4.8 and are already documented in
  `active_scaffold-pages/_kb/api-association-exports.md` and `_kb/api-core.md`.
  The website also describes the planned 4.5 removal of legacy serialization and
  `unsafe_api_associations`. At release, update its release-status wording and verify
  the migration instructions; the options hook and examples do not need a new feature page.
