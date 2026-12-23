# ActiveAdmin support

This page lists which ActiveAdmin constructs the API and client handle. Use it to decide whether a resource is ready, or which parts still need the classic admin.

## Status

- **Supported.** The construct works and returns typed output.
- **Degraded.** The construct renders, but it loses behavior. The gem logs a warning or uses a fallback.
- **In progress.** Code exists, but coverage is partial.
- **Not supported.** The construct is ignored, or the request returns an error.

Entries marked **(check)** rest on code reading or on the 2026-10-16 review. Verify them against your app before you rely on them.

Index, show, form and page responses list what they fell back to in a `degraded` array of `{kind, where, reason}`. A block that raises leaves its part of the page out instead of showing the model's defaults. A denial or a missing record raised in a block, in a `form partial:` or in a form inside a show block keeps its `403` or `404`. `where` is a structural path such as `index/column[title]` or `form/section[1]`, and `reason` names the exception class, never its message or any record data. Each entry also publishes an `ActiveSupport::Notifications` event, `degraded.reactiveadmin`, with `resource`, `action`, `kind` and `where` (plus `synthetic: true` for the doctor's own samples), and the response carries `X-Reactiveadmin-Degraded: <count>`. A cell that fails renders as an `error` node, not `empty`. For fixes in your admin code, run [`rake reactiveadmin:doctor`](doctor.md).

## Index

| Construct | Status | Notes |
| --- | --- | --- |
| `index` table with symbol and block columns | Supported | Symbol columns send typed values. Block columns render typed nodes, with HTML only where no node type fits. |
| Column `sortable` and `sort_key` | Supported (check) | The review found a 500 when sorting a block column whose symbol is a database column. The code now sorts on a copy of the column. Verify on your resources. |
| `selectable_column`, `id_column`, `index_column` | Supported | The client derives row selection from batch actions. |
| Cell block raises | Degraded | The cell renders as an `error` node and the response lists a `cell_failed` entry. The gem logs a warning. |
| Index block raises | Degraded | The index shows no columns, and sorts and CSV exports that need them are refused. It never falls back to the model's columns, which could include ones the block left out. The response lists an `index_block_failed` entry and the gem logs a warning. |
| `index as: :grid`, `:blog`, `:block`, or custom | Not supported | Ignored. The default table renders with no signal. |
| Multiple index views (`?as=`) | Not supported | Only the default view is available. |
| `actions do \|r\| item ... end` row items | Supported (check) | Rendered as row controls. |
| `per_page` array | Supported | The client offers the declared options. |
| `max_per_page` | Supported | ActiveAdmin doesn't cap `per_page`. The API clamps it to the lower of the resource's `max_per_page` and `ReactiveAdmin.config.max_per_page` (default 100), unless the resource offers larger sizes in `per_page`. |
| `pagination_total: false` | Supported | Total counts are `null`. A one-row probe finds the next page. |
| `scope_count: false` | Supported | Scope counts are omitted. |
| Scope counts (`show_count`) | Supported | Counts come back with the index response, one query per scope. |
| Scope `group:` | Supported | Each group's scopes stay together, in order of first appearance. A default scope inside a group is the current one. |
| Scope `if:` | Supported (check) | Evaluated per request. |
| `download_links` and `csv do` | Supported | `GET /api/admin/<resource>.csv` streams ActiveAdmin's CSV. The client's export UI: check. |
| Filters: string, numeric, date range, boolean, select | Supported | Typed controls in the manifest. The client offers each as a condition in its filter builder. Strings and numbers use their declared predicates (contains, equals, greater or equal…). Date ranges use between, on or after, or on or before. Selects and booleans use is. |
| Filters: `as: :datalist` or `:typeahead` with `source:` | Supported | Searched through `_options` in the condition's editor. The chip shows the option's label. |
| Filters: `as: :datalist` with `collection:` | Supported | An array, or a lambda returning values, is sent inline as a typeahead's options, searched in the editor. A lambda returning records, or more options than `inline_options_limit`, is searched through `_options`. The param is the name with `_eq`, or the name itself when it already has a predicate (`title_cont`). Classic sends the bare name, which Ransack ignores, and can't render a lambda `collection:` for a datalist. |
| Custom filter input classes (`as: :pick_one` with a `PickOneInput`) | Supported | Typed as the built-in filter input the class subclasses (select, check boxes, string, date range…). A class that subclasses none is left out, and a `filter_dropped` event names it. |
| Filters: `check_boxes` with `multiple` | Supported | An "is any of" condition, filtering with `q[attr_in][]`. The chip lists the choices. Association and numeric columns too. A relation-backed collection becomes a multiple typeahead. |
| Filter `if:` and `unless:` | Supported (check) | Evaluated per request. |
| Filter options that depend on other values | Supported (check) | `_options` evaluates the collection with the request's view context. |
| Filters disabled with `filters = false` | Supported | No filter controls are sent. |
| Undeclared `q[...]` predicates | Supported | Rejected with `400` and code `invalid`. The API honors declared filters only. |
| Custom ransackers | Supported | Used for type inference. |
| "Current filters" sidebar | Replaced | The client shows applied filters as chips. Each chip opens to edit its operator and value, and has a remove button. **Add filter** lists every declared filter. |

## Forms and writes

| Construct | Status | Notes |
| --- | --- | --- |
| `form do \|f\|` inputs, `has_many`, and errors | Supported | Field errors return in a `422` with code `invalid`. |
| `has_many` rows with a single control | Supported | Shown as a compact list instead of cards. Override per association with [`nested_layout`](dsl.md#nested_layout). A failed write names the row that failed in `row_errors`. |
| `semantic_fields_for` and `fields_for` with `index:` | Supported | Each row of a repeated group posts under the name Rails gives it (`parent[rows][0][email]`), so an API write carries the same params as the classic form. `child_index:` applies to nested-attributes associations only, as in Rails. |
| Date and datetime `input_html: {min:, max:}` and `datepicker_options: {min_date:, max_date:}` | Supported | The client disables days outside the range and flags a typed value outside it. A date, time, ISO string, number of days, or relative string such as `+1m` works. The server doesn't validate: do that in the model. |
| Content in a `form do \|f\|` block: headings, panels, `attributes_table_for`, paragraphs | Supported | Walked into typed nodes, as on a show page, and sent as `content` fields between the inputs. See [Content in a form](custom-views.md#content-in-a-form). |
| `as: :typeahead` or `:datalist` in forms | Supported | Uses `source:` and `_options`. |
| Custom Formtastic inputs in `app/admin/inputs` | Degraded | Sent as a read-only HTML field. |
| `form partial:` | Supported (check) | Formtastic inputs in the partial are typed fields. Other markup stays html. Raw inputs make the form non-submittable, and so does a partial that raises while rendering for a write: set any instance variables it needs in a `before_action`, not only in `new`. See [Custom views](custom-views.md#form-partials). |
| Form block raises | Degraded | The form has no fields and can't be submitted: open it in the classic admin. The response lists a `form_block_failed` entry and the gem logs a warning. |
| `render :new` or `:edit` after a failed write | Supported | Returns `422` with field errors, keyed by the name of the field that posts each attribute. A custom `create` can render `new` with its record in `@resource`. |
| `def new` or `def edit` that calls `super { ... }` | Supported | The block runs before the form is described, so values it sets on `resource` are the form's defaults. A block that takes the format argument is skipped. |
| Blank values | Same as classic | The server posts a null text-like or select field as `""`, as a browser would, and drops an unselected radio. Booleans, files and lists keep their types. |
| `json` fields | Same as classic | Posted as JSON text, so `permit_params :attr` takes it and your code parses it. A host that permits `attr: {}` gets the structure instead. A null posts `""`. |

## Show pages

| Construct | Status | Notes |
| --- | --- | --- |
| Attributes tables, panels, and tables | Supported | Typed `attributes_table`, `panel`, and `table` nodes. |
| Show block raises | Degraded | A raise inside a top-level element (a `panel`, `attributes_table`, `columns` or `tabs`) replaces only that element with an `error` node marked `section: true`. The other elements still render, and `_value` serves only attributes from elements that rendered. The response lists a `panel_failed` entry, such as `show/panel[2]`. A raise outside any element shows no attributes, `_value` serves none, and the response lists `show_block_failed`. Either way the gem logs a warning. |
| `tabs` and `columns` | Supported (check) | Typed `tabs` and `columns` nodes. A `column` keeps `span:`, `max_width:` and `min_width:` (plain lengths: px, rem, em or %). Columns sit side by side from tablet width and stack on phones. ActiveAdmin 4 removed both components. There the gem defines them (see [ActiveAdmin 4](#activeadmin-4)), unless your app already does. |
| Layout classes, such as `flex`, `lg:flex-row`, `w-2/3`, `mt-4`, `font-bold`, and `text-muted` | Supported | A safelisted subset maps to typed hints (layout, width, spacing, text alignment, marks, tone). Other classes are ignored and reported. See [Layout classes and inline styles](doctor.md#layout-classes-and-inline-styles). |
| Inline `style:` | Partly supported | Declarations that land exactly on the same vocabulary translate (`margin-top: 8px`, `text-align: center`, `display: flex; gap: 20px`). The rest are ignored and reported. |
| `panel header_action:` | Not supported | |
| `button_to`, `link_to` with `data-method` or `data-confirm` | Supported (check) | Converted to typed actions. Confirmation text is kept. A POST to a route of this host outside the admin navigates the browser (see [Custom views](custom-views.md#navigating-post-buttons)). |
| `paginated_collection` | Not supported (check) | Page links may drop the query string. |
| `table_for sortable:` | Degraded (check) | Sort links stay in the classic markup. |
| `status_tag`, `auto_link`, and links to resources | Supported | Typed `status` and `ref` nodes. The status (`data-status` on AA 4, the classes on AA 3, including any `class:` option) picks the color: `active` and `paid` are success, `pending` and `in_progress` warning, `failed` and `rejected` danger, `new` info. A multi-word status uses its last word (`review_failed` is danger) unless it contains `not`, `no`, `non`, `never` or `partially`. Nil and any other word are neutral. |

### Columns and tabs

The gem records the arguments you pass to `column` as data attributes when the page renders, so the typed client sizes columns the way you declared them:

```ruby
columns do
  column(span: 2, min_width: "20rem") { attributes_table }
  column(max_width: 400) { panel "Notes" }
end
```

- **Width.** Columns sit side by side, as declared, once the page content is 42rem wide (a tablet, or a laptop with the nav rail open). Below that, on a phone, they stack. Nested columns follow the page, not the column they sit in, and columns in the sidebar rail stack. When columns' min widths don't fit side by side, the ones that don't fit wrap to the next line, as in classic ActiveAdmin. Nothing scrolls sideways.
- **`span:`.** Each column takes a share of the row in proportion to its span. The default is 1. Spans are reduced to their ratio, so `span: 24` beside `span: 12` is 2:1, and scaled down proportionally when the largest is over 12. A span that isn't a positive integer counts as 1.
- **`min_width:` and `max_width:`.** These limit a column within its share. The share a capped column gives up goes to the others. A bare number means pixels, as in ActiveAdmin. Only plain lengths (px, rem, em, or %) reach the client. Other values, such as `calc()` or `var()`, are dropped.

Each `tabs` group keeps its selected tab in the URL. The first group uses `?tab=`, and later groups use `?tab2=`, `?tab3=`, and so on, in page order. Sidebar groups are numbered after the main content's. Groups inside form content get their own prefixed parameters, so groups in different `has_many` rows don't collide.

## Actions

| Construct | Status | Notes |
| --- | --- | --- |
| `action_item` | Supported (check) | Rendered as header actions. Guards are honored. |
| `clear_action_items!` | Supported | |
| `expose` in `reactive do` | Supported | Lists a member or GET collection action as a header button. |
| Member action with POST, PUT, PATCH, or DELETE and `redirect_to` | Supported | Returns `{ok, id, message, location}`, or `422` with errors. |
| Member action with GET that renders a template | Degraded | Served through the ladder as native, frame, or iframe. Returns `501 unsupported` when no mode fits (check). |
| Member GET that changes data and redirects | Degraded (check) | Avoid it. The client may run the action again when it follows the redirect. |
| `send_data` and `send_file` | Degraded (check) | Frame mode downloads attachments. Check the native path. |
| `render json:` in an action | Supported | Passed through as the response body. |
| `respond_to` and custom responders | Degraded | Writes run as HTML and are translated to JSON. A GET without a `reactiveadmin` branch returns `501 unsupported`. |
| `redirect_back` and referer redirects | Degraded (check) | The referer is a client path, not always a route the API knows. |
| `collection_action` | Supported (check) | A GET collection action can be exposed. A write action needs a form. |
| `controller do` overrides | Supported | The gem prepends its modules, so `super` reaches them. |
| Flash messages | Supported | `notice` becomes a toast. `alert` and `error` become errors. Other keys are dropped. |
| Nested resources with a required `belongs_to` | Supported | Routes under the parent. Top-level keys return `404`. |
| Optional `belongs_to` | Supported | Top-level and nested routes both work. |
| Decorators (`decorate_with`) | Supported (check) | ActiveAdmin applies decorations to the records. The gem has no dedicated spec for them. |

## Pages, menus, and chrome

| Construct | Status | Notes |
| --- | --- | --- |
| `register_page` content | Supported (check) | Served at `/api/admin/_pages/<key>`. Plain content is typed, and Formtastic forms become native `form` nodes. Raw forms fall back to frame, scripts to iframe. |
| Page actions | Supported (check) | |
| Page sidebars | Not supported | |
| Custom ERB templates | Degraded | Chosen by the ladder: native for Formtastic-only forms, otherwise frame, iframe, or custom. |
| Menu `parent`, `priority`, `if`, and `url` | Supported | AA's menu. |
| `ReactiveAdmin.menu` overlay | Supported | See [DSL](dsl.md#menu-overlay). |
| Utility navigation, site title, logout, and favicon | Supported | Served in the manifest's `site` object. |
| Breadcrumbs | Supported (check) | Built by the client. |
| `display_name` and `display_name_methods` | Supported | |
| Active Admin comments | Not supported | The gem doesn't hide a registered `comments` resource (check). |
| Impersonation banner | Not supported | |
| ActiveAdmin JavaScript | Supported | Datepickers, has_many add and remove, dropdowns, and confirmations are rebuilt in the client. Frame mode doesn't run classic JavaScript. Iframe mode does. |
| Localization | Degraded | Dates follow `localize_format`. Client UI strings are English only (check). |
| Authentication and CSRF | Supported | See [Security](security.md). |
| Pundit adapter and per-row permissions | Supported | Each row carries its own `permissions`. |
| `authorize_custom_actions` | Supported | See [Configuration](configuration.md). |

## ActiveAdmin 4

ActiveAdmin 4 isn't supported yet (see the [overview](overview.md)). One gap is closed already. ActiveAdmin 4 removed `columns` and `tabs`, so `columns do ... end` or `tabs do ... end` in an admin file raised before the gem saw any markup. The gem now defines both, with the same DSL (`column span:, max_width:, min_width:` and `tab "Title", id:`) and the markup the typed walker reads, so the JSON is the same as on ActiveAdmin 3.

On a classic page, the columns sit in a flex row that shares the width by span. All tab panels show, with the titles linking to them, because the gem adds no JavaScript. The typed client switches tabs itself.

If your app defines its own `columns` or `tabs` with `builder_method`, the gem leaves that name alone, as long as your component's class is loaded when the app boots. An autoloaded component that nothing references by constant never runs `builder_method`, so the gem's version renders instead. Require it from an initializer to be sure.
