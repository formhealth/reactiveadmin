# Changelog

All notable changes to this project are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project aims to follow [Semantic Versioning](https://semver.org/) from 1.0.

## 0.9.0

A minor release: AA `columns` in the React client lay out as declared from tablet width, so existing pages with three or more columns change layout.

### Upgrading

- In the React client, three or more AA `columns` now sit side by side on tablets and laptops, where they used to stack, and a column's `max_width:` gives its leftover share to the other columns. Check pages that relied on the stacked layout. Add `min_width:` to columns that need more room; they wrap rather than shrink past it.

### Changed

- AA `columns` sit side by side, as declared, once the page content is 42rem wide, whatever their count. Three columns used to stack until 64rem and four or more until 80rem, which most laptops never reached. Columns whose min widths don't fit wrap to the next line.

## 0.8.0

A minor release: it adds an optional OAuth authorization server for MCP clients. A host that doesn't set `config.mcp.oauth.issuer` sees only the two changes below.

### Upgrading

- `code_verifier` and `mcp_request` are added to `filter_parameters` in every host, so a column with either name is masked like any other filtered column.
- In the React client, two AA `columns` now sit side by side down to 42rem of container width (about a 1024px screen), where they used to stack. Check pages that relied on the stacked layout.
- To turn on the authorization server, see [MCP](docs/guide/mcp.md#built-in-authorization-server). Setting `issuer` adds boot checks: an https origin outside development and test, the `find_user` and `eligible` hooks, a page that calls `connections_page`, write and reveal scopes distinct from the read scope, and, outside development and test, a cache shared by every process (not null, memory or file).

### Added

- A built-in, stateless OAuth 2.1 authorization server for read-only MCP clients (`config.mcp.oauth`), with no database tables: authorization code with PKCE S256, loopback redirects, allowlisted client IDs, 12-hour access tokens without refresh, and a consent box for a page of your own (`ReactiveAdmin::Mcp::OAuth.connections_page`). Its tokens authenticate only on `_mcp`. Off unless `config.mcp.oauth.issuer` is set; with it set, boot requires an https issuer outside development and test, and a write and reveal scope distinct from the read scope. See [MCP](docs/guide/mcp.md#built-in-authorization-server).
- `Audit.publish` takes `client_id:` and `channel:`, and the envelope has `oauth_*` kinds.

### Changed

- Two AA `columns` sit side by side from 42rem of container width, down from 48rem. A pair nested in a 2/3-wide column now stays side by side on a laptop-width page, as in classic, rather than stacking. Three or more columns are unchanged.

## 0.7.0

A minor release: it changes what bearer tokens may do. Session requests, and so the React client, are unchanged.

### Upgrading

If your bearer resolver returns a bare user, or a hash without `scopes:`:

- Those tokens are now read-only. To keep writes, return the token's granted scopes, including `admin:write` (`config.mcp.write_scope`): `{user:, scopes: %w[admin:read admin:write]}`.
- To let a token read full values (`_value` and `reveal_value`, CSV exports, long text in edit forms), grant `admin:reveal` (`config.mcp.reveal_scope`) as well.
- Add `admin:reveal` to the `scopes_supported` in your protected resource metadata.
- To keep the old behavior while you migrate, set `config.mcp.write_scope = nil` or `config.mcp.reveal_scope = nil`.

The reveal scope covers what the gem renders. Markup your own code prints (custom action templates, pages, explicit `show` and `index` blocks, panels, sidebars, form-block content, frames) goes out as rendered, values included. Restrict it with your authorization policy or an `api` guard. `mcp :none` keeps it from MCP agents only, and masking covers values shown through ActiveAdmin's display helpers. See [Security](docs/guide/security.md#bearer-tokens) and [MCP](docs/guide/mcp.md#2-require-scopes).

### Changed

- **Behavior change for bearer tokens.** A token whose resolver returns a bare user, or no `scopes:`, now holds only `config.mcp.read_scope`. It can read, but writes answer `403` `insufficient_scope` naming `admin:write`, and `tools/list` leaves out the write tools. Such a token could write wherever a resource's MCP mode allowed. To keep writing, return the token's scopes from the resolver (`{user:, scopes: %w[admin:read admin:write]}`), or set `config.mcp.write_scope = nil`. Session requests are unchanged.
- **Behavior change for bearer tokens.** Full values need the new `config.mcp.reveal_scope`, `admin:reveal` by default, besides the read scope. Without it, `_value` (the `reveal_value` tool, or a client following an `expand_path`) and CSV exports answer `403` `insufficient_scope`, and an edit form (and `get_form`) sends text over `inline_text_limit` bytes as a `summary` with `value: null`, as it does a large json value. A custom form input with no typed control comes as an empty `html` field. Markup the host prints (templates, pages, show panels, sidebars, form blocks, frames) still goes out as rendered. `tools/list` leaves out `reveal_value`, and `tools/call` answers it as an unknown tool. Masked attributes stay masked either way. Set `reveal_scope = nil` for the old behavior. Session requests are unchanged. Add `admin:reveal` to the `scopes_supported` your protected resource metadata advertises.
- More `status_tag` words pick a color. Success: `active`, `approved`, `published`, `paid` and similar. Warning: `in_progress`, `processing`, `scheduled`, `review`, `overdue`. Danger: `rejected`, `cancelled`, `expired` and similar. Info: `new`, `open`, `submitted`. A multi-word status such as `review_failed` uses its last word, unless one of its words is `not`, `no`, `non`, `never` or `partially` (`not_approved` and `partially_paid` stay neutral). A nil status (`unset`) is neutral on both versions; on AA 3 it had been danger. Any other word stays neutral.

- Dependencies, development and CI only: `action_text-trix` 2.1.21 and `crass` 1.0.10, for new advisories.

### Fixed

- On ActiveAdmin 4 (still a probe), a `status_tag` picks its color from `data-status`, where AA 4 puts the status. It had been read only from classes, so AA 4 tags rendered neutral unless a `class:` option named a color word.

## 0.6.1

### Changed

- Dependencies. In the packaged client: `dompurify` 3.5.1 and `@fontsource-variable/ibm-plex-sans` 5.3.1. Development and CI only: `vitest`, `@vitest/browser`, `axe-core` and `oxlint`.

### Fixed

- A show page whose block raises inside one panel keeps its other panels. Each top-level element (`panel`, `attributes_table`, `columns`, `tabs`) fails on its own: an `error` node marked `section: true` takes its place, and the client shows it as "Couldn't display this section" with a link to the classic admin. The response lists a `panel_failed` entry, and `_value` serves only attributes from panels that rendered. Since 0.4.0, one failing panel had blanked the whole page. A raise outside any element still blanks it, and denials and missing records still answer `403`/`404`.
- A filter that uses a custom input class (`filter :weight, as: :pick_one` with a `PickOneInput < ActiveAdmin::Inputs::Filters::SelectInput`) is typed as the built-in input it subclasses. It was left out of the index filters.
- A form section that raises inside wrapper elements (`div do inputs do ... end end`, where an input reads something the request doesn't have) no longer corrupts the rest of the form. Arbre left the elements it was building open, so a wrapper could become its own child, and rendering the form overflowed the stack. That took down `_openapi` for the whole app. The section now shows as unavailable, and the rest of the form records as usual.
- `_openapi` no longer fails as a whole when a resource's form overflows the stack while it is probed. `SystemStackError` isn't a `StandardError`, so it escaped the per-part and per-resource guards. That part is now documented generically with an `openapi_degraded` event, and a resource that can't be documented at all is left out with `openapi_document_dropped`. The doctor reports such a form as a finding instead of stopping the run.
- A page that is also a menu parent (another item declares `menu parent:` with its label) opens in the client. The client treated it as having no screen and sent every visit back to classic.
- A resource or page that is also a menu parent stays one click away in the client's menu, search and command palette: it leads its group as its own item. The group only expanded, so the parent's own index or page had no link.
- The command palette lists every page and resource index the user can open: the utility menu's pages (not sign out), and each listable resource no menu item leads to (`menu false`, or an optional `belongs_to`), by its plural name. It only listed the main menu's leaves.

### Documentation

- `as: :datalist` filters with `collection:`: an array or lambda of values is inlined as typeahead options, and a lambda returning records is searched through `_options`.

## 0.6.0

### Fixed

- A denial or a missing record raised in a `form partial:` or in a form inside a show block keeps its `403` or `404`. It was answered as a degraded `200` with the form shown empty or framed.
- A `form partial:` that raises while rendering refuses create and update, including through a stand-in record. It used to accept writes checked by `permit_params` alone. A partial that reads instance variables only a custom `new` sets now fails on writes: set them in a `before_action`.
- A `HEAD` request to a custom action that renders a native template answers as the `GET` does. It took the after-a-write path and could answer 422 or 501.

## 0.5.0

### Changed

- The client's index filters are a condition builder instead of a wall of controls. "Add filter" lists every filter the resource declares, with its type, and typing narrows the list. Picking one opens an editor for its operator and value. Applied filters show as chips that open to edit, and each has a remove button. Text and number filters use their declared predicates (contains, equals, greater or equal…). Date ranges offer between, on or after and on or before. Selects, booleans and typeaheads offer "is", and checkboxes or multiple selects offer "is any of". State stays in the same `q[...]` params, so links and back work as before. `/` opens the list.
- Client styling: content sits on the card surface and the sidebar on the page background. The active menu item is a solid primary pill, scope tabs are underlined with the primary color, header actions are outline buttons, and record links use the primary color. Theme token values are unchanged.

## 0.4.0

### Added

- `columns` keep ActiveAdmin's `column span:`, `max_width:` and `min_width:`: the `column` node carries `span`, `min_width_css` and `max_width_css`, and the client sizes each column in proportion to its span within those limits. They were dropped, and every column was the same width. On ActiveAdmin 3 the gem records the DSL arguments as data attributes on the column (a prepended `Column#build`) instead of reading them back from AA's inline CSS. Spans are reduced to their ratio and scaled down proportionally past 12.
- ActiveAdmin 4 adapter: `columns` and `tabs`, which AA 4 removed, are defined by the gem (unless the host already defines them), so `columns do ... end` and `tabs do ... end` in admin files no longer fail. They render AA 3's markup, so the walker reads them as before.

### Changed

- Dependencies. In the packaged client: `@tanstack/react-table` 9, `radix-ui` 1.8.4, `react-router` 8.5.3, `dompurify` 3.5.0 and `tailwind-merge` 3.7.3. Development and CI only: `vite`, `msw`, `@vitest/browser-playwright`, `playwright`, `@types/*`, `puma`, `rack`, `websocket-driver` and `pg`, plus overrides for vulnerable `glob`, `minimatch` and `cross-spawn`.

### Removed

- Ruby 3.4 support. The gem now requires Ruby 4.0 or later.

### Fixed

- `columns` go side by side by the width of the content area instead of the viewport, so the nav rail no longer squeezes them: two columns from 48rem, three from 64rem, more from 80rem.
- Attributes tables size the label column to the longest label (up to 12rem) and stack labels over values when the panel is narrow, so values no longer collapse in a side column.
- Tables in show panels (`table_for`) wrap long cells instead of keeping every cell on one line, so they no longer scroll sideways in a card or widen their column. Index tables are unchanged.
- Each tab group on a page keeps its own query param (`?tab=` for the first, then `?tab2=`, ...), so choosing a tab in one group no longer resets the others or switches tabs with the same title.

### Security

- A failed `index`, `show` or `form` block no longer falls back to the model's defaults, which could expose columns, attributes or fields the block left out. The index shows no columns (so a sort or an API CSV export that needs them is refused, even without `strict_defaults`), the show page no attributes (and `_value` serves none), and the form no fields and can't be submitted. The degraded reason says what was left out. A denial or missing record raised in a block, including a Pundit one or one wrapped in a template error, now keeps its `403` or `404` instead of being swallowed. Closes #8.

## 0.3.0

### Changed

- **Custom actions in the contract.** `core.yaml` declares GET member actions (`runMemberActionGet`, answering `ActionGetResponse`: a form, page content, options or a redirect's result), lets action writes answer `ActionWriteResponse` (a result or a re-rendered form), and declares their `501 unsupported`. The OpenAPI document gives member, collection and page actions the same responses.

### Fixed

- The client's files (`ui.asset_prefix`) are answered by a Rack middleware placed before the cookie and session middleware. They were served from the router, behind the session, so a host whose stack loads the session sent `Set-Cookie` on public, immutable responses, which a CDN could cache and hand to other visitors. Files that aren't hashed now say `Cache-Control: no-cache` themselves instead of relying on later middleware.

## 0.2.0

### Added

- **MCP agent workflow tools.** `count_records` returns the total and per-scope counts for filters and a scope, through the index's own guards, with no rows. `update_record` takes `dry_run: true` and returns each field's `from` and `to` without saving; it is the API's `PATCH ... dry_run`, validated inside a rolled-back transaction, with masked values hidden and no `write` audit event. It previews only plain attributes the form offers a control for, and in-memory nested rows, and `dry_run` is refused anywhere but update. `prompts/list` and `prompts/get` serve three runbooks (`find_record`, `review_recent_changes`, `bulk_update`), offered only when the token can use the tools they name, and `initialize` advertises the `prompts` capability.
- A project website on GitHub Pages (`apps/site`, VitePress): a landing page, the guides and the changelog, plus a demo of the React admin that runs on mock data (`pnpm --filter standalone build:demo`).
- The crawl runs against a host app: `--base-url` takes a host's admin URL, `--auth` names a login hook, and the `reactiveadmin-crawl` bin runs it from a checkout. Docs warn that crawling real data creates audit reads and recommend a dedicated user.
- Performance budgets for the crawl (`--budget=p95=1500`, `--budget=index.max=4000`, `--budget-file`): the run exits non-zero and the report lists the screens over the limit.
- `--parity` compares each index's first page (row count and record ids, never values) with classic ActiveAdmin. Table rows, cards and grid items carry `data-row-id`.
- Keyboard navigation on index pages: `j`/`k` or the arrow keys move a visible row cursor in the table, card and grid views, `Enter` opens the row, `x` selects it when the resource has batch actions, and `/` focuses the filters. Press `?` for a dialog listing the shortcuts on the current screen.
- The gem ships a prebuilt React client (`gem/vendor/client`, built by `rake package`), so installing it from RubyGems needs no repository checkout and no Node.js. It is stamped with the gem version and manifest `schema_version`, and served only while they match. Builds refer to their own files relatively, so the packaged client works under any `ui.asset_prefix` or CDN, and `RA_ASSET_PREFIX` is gone. `config.ui.client_assets` and a host's own build (`rake reactiveadmin:client:build`) both win over it.
- A `packaged gem` CI job that builds the gem, installs it from a local index and smoke-tests the manifest and the client page.
- A `release` workflow: pushing a `v<version>` tag builds the gem with the client, smoke-tests it, publishes it to RubyGems with trusted publishing after maintainer approval, and creates a GitHub release from the CHANGELOG. The gem now includes the README, LICENSE and CHANGELOG, and lists Form Health as its author.
- `rails generate reactiveadmin:install`, which asks how to start (guided by default: `config.expose = :listed` with a generated `app/admin/menu.rb` listing every registration to prune, and an initializer annotated with `TODO(setup)` notes; quick: `expose :all`; strict: only what's listed, plus the dashboard and anything marked `reactive { expose true }`), which attributes to mask (proposed from `db/schema.rb`), whether to turn on MCP, and who may switch to the new admin, adding the switch to the dashboard. Every answer is also a flag (`--preset`, `--mask`, `--mcp`, `--ui`, `--yes`). It mounts the routes, serves ActiveAdmin's namespace, boots the app to check the setup, and changes nothing when run again.
- Typed react-query hooks per resource (`useListAuthors`) generated from a host's own `rake reactiveadmin:openapi` document with `reactiveadmin-gen`, through the client's `apiFetch`, optionally split by tag. CI generates and typechecks them against the dummy app.
- Rollout telemetry: the client reports caught crashes, names only, to `POST {mount}/admin/_client_errors` (a `client_error.reactiveadmin` event and `config.error_reporter`, in the `client_error` rate-limit bucket), which `config.ui.client_errors = false` turns off, and `rake reactiveadmin:readiness` combines each resource's doctor mode with recent `degraded` and client error counts (`config.event_counts`) as a checklist for leaving classic.
- `rake reactiveadmin:fixtures` records scrubbed JSON fixtures of the manifest, meta, index, show and form payloads from a running app, and `fixtureHandlers` turns them into MSW handlers for Storybook.
- A statement that the client needs React 19.2 or later. A React 18 install fails because React Router 8 and the client use React 19 APIs.
- A unified audit envelope: every audit event is also published as `audit.reactiveadmin` with one schema (kind, user, resource, action, record ids, channel, client id, request id, correlation id, outcome, time, details), and `ReactiveAdmin.on_audit { |event| ... }` subscribes to it. The existing events are unchanged.
- MCP writes carry the tool call's `correlation_id`, `channel: "mcp"` and the token's `client_id` in the envelope.
- Batch-action write events carry the selected ids as `record_ids`.
- `config.audit_views` (default `false`) publishes a `view` envelope for API show and edit reads.
- Switching between the classic and new admin publishes a `ui_switch` envelope.
- Panels' `header_action` (the method form) records as typed `header_actions`, kept through form content and MCP.
- Grid, blog and block index views show a selection checkbox per record when the resource has batch actions.
- `ReactiveAdmin::RSpec.contract_examples` (`require "reactive_admin/rspec"`) runs each registration's meta, index and show against the contract in a host's own suite.

### Changed

- The minimum Rails version is now 8.1.
- The middleware serves the client's page only once `config.ui.available` names who may use it. Until then, upgrading changes nothing, even though a client is now installed.

### Security

These close gaps in the API and change what some clients get. Review them before you upgrade.

- **Disabled nested fields.** A write drops the params of a has_many row's disabled fields, as it already did for top-level fields. A row is held to the saved row its `id` names, or to a new row's fields, whatever index the client sent it at.
- **Mutating GET actions.** GET and HEAD actions stay reads. Declare a GET action that changes data with `reactive { unsafe_gets :name }`: it then needs the write scope, is write-audited, is refused by `api :read_only`, and needs MCP confirmation in `run_action`.
- **MCP is read-only by default (behavior change).** Each resource and page has an MCP mode: `config.mcp.default` (new, `:read_only`) or `reactive { mcp :full | :read_only | :none }`, with `mcp actions: [...]` to let agents run named custom or batch actions on a read-only resource. Agents lose `create_record`, `update_record`, `delete_record`, `get_form` and every `run_action` but GET and HEAD actions not listed in `unsafe_gets` on any resource that doesn't opt in, whatever the token's scopes; add `mcp :full` where agents must write, or set `config.mcp.default = :full` for the old behavior. `:none` leaves a resource out of MCP. `tools/list` hides tools no resource offers, a tool called on a resource whose mode excludes it fails as an unknown resource, and the API refuses MCP-dispatched requests the mode excludes. A mode never widens an `api` guard. `rake reactiveadmin:doctor` adds an "MCP surface" section and warns (`mcp_full_sensitive`) about `:full` on sensitive or masked resources.
- **MCP.** `tools/call` answers a tool the token's scopes hide as an unknown tool. `run_action` runs only the member, collection and batch actions the resource declares, and uses a method the action declares rather than the one the caller asks for.
- **Frames.** A frame form or `data-method` link that isn't a GET is sent, with the session's CSRF token, only to an admin page; anything else is refused, including paths with encoded separators (also inherited from the page URL) or control characters.
- **CSV exports without a `csv` block.** An API export of such a resource takes the attribute columns of its `index` block, or the secure default columns when it has no table index, instead of ActiveAdmin's id and every content column. Columns that an index block computes are no longer exported. The secure default columns leave out encrypted, filtered, masked and binary columns; columns an index block names are the host's choice and aren't filtered, and masked values are exported raw when `mask_csv` is off. Under `strict_defaults` such an export answers `422` unless a table index block supplies the columns. The table index decides the columns whatever `as` view is requested. Classic exports keep their columns. Declare a `csv` block to choose the columns.
- With `mask_csv` on, a masked key nested inside a json column is masked in any export, classic included.
- The CSV formula escaping flag is per request, so concurrent classic and API exports no longer share it.
- **Filter options and conditions.** The options of a filter on a plain column list only values from rows the user may read. A filter hidden by `if:` or `unless:` answers `404` for its options, and the API refuses its `q` keys with `400`. Option cache keys include the user id. A bounded `distinct` scope that doesn't project the column or its primary key offers no options.

### Fixed

- Filter and form option lists that read request params (such as other filters' values) are no longer served from the option cache across different params.
- A native view whose API answers 501 reopens in the frame or iframe the action allows, keeping its dialog or sheet and its query, instead of failing.
- A sort picked in the table view is checked against the table's columns when another index view is shown.
- `openapi/core.yaml` ships in the gem; the OpenAPI document failed to build from an installed gem without it.
- `config.mount_path` is normalized: a trailing slash (`"/api/"`) or a root mount (`""`) no longer breaks prefix checks such as contract lookup and CSV export detection.
- Switching resources no longer shows the previous resource's rows while the next index loads.
- A scope group's label isn't announced twice by screen readers.

## 0.1.0

First public release. The gem and the client are early: interfaces may change before 1.0.

### Added

- A JSON API (`application/vnd.reactiveadmin+json`) served through your ActiveAdmin controllers, so filtering, scoping, sorting, pagination, authentication, authorization and the write path match the classic pages.
- Typed manifests, index, show and form payloads: Arbre component trees become typed nodes, Formtastic forms become typed form schemas (including `has_many` nested rows), and views that can't be represented natively fall back to sanitized HTML or an embedded classic page.
- A generated OpenAPI 3.1 document, filtered to what the requesting admin may access.
- An MCP server (`{mount}/_mcp`) whose tools call the same API, with bearer-token authentication and read and write scopes.
- A registration DSL (`reactive do ... end`) for option sources, masking, query params and API guards, and a menu overlay DSL.
- Security controls: explicit exposure (`config.expose = :listed`), API guards (`api false`, `:deny`, `:read_only`, `:session_only`, custom guards), attribute masking, summarized and tokenized JSON values, rate limits, optimistic locking for edits, and audit notifications that carry ids and no record data.
- Marking a resource as sensitive (`config.sensitive_resources`, `reactive { sensitive true }`) so that typeahead, option and label lookups that return its records publish a `lookup.reactiveadmin` event.
- `rake reactiveadmin:doctor`, `reactiveadmin:legacy` and `reactiveadmin:styles` to measure how much of an admin renders natively and what still depends on classic ActiveAdmin.
- A React client (Vite, TypeScript, Tailwind CSS, shadcn/ui, TanStack Table, React Query, orval) with filter bars, scope tabs, batch and member actions, typeahead and date controls, a JSON editor, a command menu, light and dark themes, and Storybook stories checked with axe.
- Serving the client at the classic admin's URLs, chosen per person by a cookie (`config.ui`, `reactiveadmin_ui_toggle`, `rake reactiveadmin:client:build`).
- An end-to-end crawl (`pnpm crawl`, `pnpm crawl:dummy`) that visits every screen the manifest describes.
- CI for the gem (Standard Ruby, an RSpec matrix over the default, custom and Pundit authorization adapters on SQLite and PostgreSQL) and for the client (contract drift, types, lint, tests, builds, Storybook, accessibility, crawl).

### Naming

The sensitive-data feature was named after one kind of sensitive data during development. It is now generic, and there is no alias for the old names:

- `config.phi_resources` is now `config.sensitive_resources`.
- `reactive { phi true }` and `reactive { phi false }` are now `reactive { sensitive true }` and `reactive { sensitive false }`.
- The `phi` option stored in a registration's `reactive_options` is now `sensitive`.
- The internal `ReactiveAdmin::LookupAudit.phi?` is now `sensitive?`.
- The OpenAPI descriptions of the JSON value endpoint now say that it is audited as a sensitive-data view. The `lookup.reactiveadmin` notification and its payload are unchanged.
