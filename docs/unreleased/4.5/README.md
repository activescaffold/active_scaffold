# Documentation drafts for ActiveScaffold 4.5

Collect documentation for new and changed behavior here while 4.5 is unreleased.
These files are publication drafts; active_scaffold.eu remains the published API documentation.
Keep each topic in a separate Markdown file and update it when its implementation changes.

At release, reconcile these drafts with the existing website documentation and publish the
relevant additions and corrections. Remove a draft once its content has been incorporated.
Keep installation instructions and the [4.5 upgrade guide](../../../README.md#upgrading-to-45)
in the project README and release notes in
[CHANGELOG.rdoc](../../../CHANGELOG.rdoc). Method and module reference documentation
can also be added through RDoc.

## Feature documentation inventory

Reviewed against the Unreleased changelog on 2026-12-18. Website status reflects
the local `active_scaffold-pages` review on 2026-12-01. Proposed updates below
include drafts added since that review.

| Feature | Release draft | Website status or proposed update |
| --- | --- | --- |
| Request lifecycle events | [Request events](request-events.md) | JavaScript events and plugin migration guide |
| API pagination and total headers | [API pagination](api-pagination.md) | Removed until 4.5: `_kb/api-list.md`, `api_pagination` |
| Insert action columns and layout groups | [ActionColumns#insert](action-columns-insert.md) | Removed until 4.5: `_kb/api-action-columns.md`, `insert` |
| Choices.js bridge | [Choices bridge](choices-bridge.md) | Removed until 4.5: `_kb/form_ui-types.md` and `_kb/search_ui-types.md` |
| Dynamic list filters and nested links | [Dynamic filters](dynamic-list-filters.md) | Extend `_kb/api-filter.md` and `_kb/api-list.md` |
| Per-request URL filter column hook | [parameter_filter_columns](parameter-filter-columns.md) | Removed until 4.5: `_kb/api-core.md`, marked v4.5+ |
| Declarative custom actions | [Custom actions](custom_actions.md) | Extend `_kb/adding-custom-actions.md` with `config.custom_actions.add` |
| Batched iteration and ordering | [each_record_in_scope](each-record-in-scope.md) | Update `_kb/api-list.md` |
| Member authorization, association links and blank labels | [Action links](action-links.md) | Update the action link, custom action and list column documentation |

The inventory covers new APIs and changes to existing behavior. Keep fixes
and internal changes in the changelog. For features introduced in 4.4.x,
update the existing website pages when 4.5 removes a compatibility path.

API pagination, `ActionColumns#insert`, Choices.js, and `parameter_filter_columns`
were checked against the local `4-4-stable` branch and are absent there. Their
website sections were removed on 2026-12-01 to avoid documenting unreleased APIs.
Restore them from these drafts at the 4.5 release in the indicated website pages.

## Existing website documentation to review at release

- API association exports were introduced in 4.4.8 and are already documented in
  `active_scaffold-pages/_kb/api-association-exports.md` and `_kb/api-core.md`.
  The website also describes the planned 4.5 removal of legacy serialization and
  `unsafe_api_associations`. At release, update its release-status wording and verify
  the migration instructions; the options hook and examples do not need a new feature page.
