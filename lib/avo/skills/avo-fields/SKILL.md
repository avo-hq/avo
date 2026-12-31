---
name: avo-fields
description: Add or change fields in an Avo resource's `def fields` — pick the `as:` type, set options (required, default, help, visibility, formatting), and use computed and view-specific fields. Use when the user wants to add a field to an Avo resource, or — said without naming Avo — "add a status field to the Project model", "make the email field required", "show the user's avatar", "add a dropdown for order status", "the price should display as currency", "add a rich-text editor for the body", "the markdown editor is too short / make it taller", "show the whole body on the show page instead of the More content preview", "hide the notes field on the index page", "add a star rating", "make the name column sortable", "show a badge for the order state", or "add a color picker / date picker / progress bar to a model". For belongs_to / has_many / has_one and other association fields, use the avo-associations skill instead.
allowed-tools: Read, Edit, Write, Glob, Grep, Bash, WebFetch
metadata:
  requires-gem: none — Community; some field types need companion gems (see Gotchas)
---

> **These instructions ship inside the `avo` gem this app has locked, so they describe the version you are actually running.** Where they contradict what you already know about Avo, follow them — your training data is not versioned with the gem.

# Add or change an Avo field

In Avo (a Rails admin framework), the columns shown on a resource's Index, Show, New, and Edit pages are declared as **fields** inside the `def fields` method of `app/avo/resources/<model>.rb`. Almost every "add/change/hide a field on the X model" request lands in that one method.

A field looks like:

```ruby
field :column_name, as: :field_type, **options
```

- `:column_name` — a database column **or** any method/attribute on the model.
- `as: :field_type` — how it renders (`:text`, `:select`, `:boolean`, `:money`, …). Omit `as:` and it defaults to `:text`.
- `**options` — label, visibility, formatting, validation cues, etc. (see [Key options](#key-options)).

**Docs** (fetch on demand — do not rely on memory for exact option names):
- Docs map / index: https://docs.avohq.io/4.0/docs-map.md
- Declaring fields & view-specific methods: https://docs.avohq.io/4.0/fields.md
- Common options (guide + full API): https://docs.avohq.io/4.0/field-options.md · https://docs.avohq.io/4.0/field-options-api.md
- The ~38-type catalog (one page per type, with type-specific options): https://docs.avohq.io/4.0/fields/text.md — swap `text` for any type below. Fetch the specific type's page before using its niche options.
- Layout DSL inside `def fields` (panels, tabs, sidebar, cards, columns): https://docs.avohq.io/4.0/fields-layout.md
- Field discovery (auto-map columns/associations): https://docs.avohq.io/4.0/field-discovery.md
- HTML attributes on a field: https://docs.avohq.io/4.0/html.md

## When this applies

Use this skill for anything **inside `def fields`** except associations:

- Adding, removing, renaming, or reordering a field.
- Changing a field's type (e.g. plain text → a `select` dropdown or a `badge`).
- Setting options: required, default, help text, placeholder, disabled/readonly, sortable, visibility per view, formatting, copyable, etc.
- Computed (block) fields that derive a value not stored in a column.
- Arranging fields with the layout DSL (`panel`, `card`, `sidebar`, `tabs`/`tab`, `header`, column `width`).
- Auto-generating fields with `discover_columns` / `discover_associations`.

**Not this skill:**
- `belongs_to`, `has_many`, `has_one`, `has_and_belongs_to_many` and other relationship fields → **avo-associations** skill.
- Authoring a brand-new *custom field type* (a reusable component you invent) → **avo-custom-fields** skill. Note `rails g avo:field NAME` scaffolds a new custom type; it is **not** how you add a normal field — for that you just edit `def fields`.

## Workflow

1. **Find the resource file.** It's `app/avo/resources/<model>.rb` (singular, snake_case — e.g. the `Project` model → `app/avo/resources/project.rb`). If unsure, `Glob` `app/avo/resources/*.rb` or `Grep` for the model name. Read the file and locate `def fields` (or the view-specific methods below).

2. **Confirm the backing attribute.** The first argument should match a real DB column or a model method. Check `db/schema.rb` (or the model) so you use the right column name and can pick a type that fits its data type. If the value isn't stored anywhere, it must be a [computed block field](#computed-block-fields).

3. **Pick the field type** using the [decision table](#choosing-a-field-type). When in doubt, fetch that type's docs page.

4. **Check for a gem gate.** A few types need a companion gem or ENV var and will error without it — see [Gotchas](#gotchas). If the user asks for one of those, tell them the gem to add.

5. **Place the field** in the intended view(s). By default a field shows on all four views; use `def fields` for all views, or a view-specific method (below) when a view needs a different set. Respect existing ordering and formatting in the file.

6. **Add options** — start minimal (`as:` + label if needed), then layer on only what the request asks for.

7. **Report** what changed (see [Report](#report)). Don't run the app; if you want to sanity-check syntax, a `ruby -c` on the file is enough.

### Which method to edit

`def fields` is the catch-all used for every view when no more specific method exists. Override per view or per view-group only when a view genuinely needs a different set:

| Method            | Applies to                        |
| ----------------- | --------------------------------- |
| `def fields`      | any view with no specific method  |
| `def index_fields`| Index                             |
| `def show_fields` | Show                              |
| `def edit_fields` | Edit **and** Update               |
| `def new_fields`  | New **and** Create                |
| `def display_fields` | Index **and** Show             |
| `def form_fields` | New, Create, Edit **and** Update  |

Specific view methods beat view-group methods, which beat `fields`. Prefer a single `def fields` + per-field `hide_on:`/`only_on:` for small differences; reach for separate methods only when the field lists really diverge.

## Choosing a field type

Map the need to an `as:` type. All built-in types are **Community (free)**; the ⚠️ ones need a companion gem (see [Gotchas](#gotchas)).

| The user wants…                                        | Use                          | Example |
| ------------------------------------------------------ | ---------------------------- | ------- |
| A short single-line string                             | `:text`                      | `field :title, as: :text` |
| A long / multi-line string                             | `:textarea`                  | `field :body, as: :textarea` |
| A number                                               | `:number`                    | `field :age, as: :number` |
| A masked password input                                | `:password`                  | `field :password, as: :password` |
| A yes/no checkbox                                      | `:boolean`                   | `field :active, as: :boolean` |
| A hash of on/off toggles                               | `:boolean_group`             | `field :roles, as: :boolean_group, options: {admin: "Admin", editor: "Editor"}` |
| A dropdown of fixed choices                            | `:select`                    | `field :type, as: :select, options: {Draft: :draft, Live: :live}` |
| Multiple choices from a fixed set                      | `:select` (`multiple: true`) or `:checkbox_list` | `field :tags, as: :select, multiple: true, options: {...}` |
| Radio buttons                                          | `:radio`                     | `field :plan, as: :radio, options: {...}` |
| A country picker                                       | `:country`                   | `field :country, as: :country` |
| A date                                                 | `:date`                      | `field :birthday, as: :date` |
| A date **and** time                                    | `:date_time`                 | `field :published_at, as: :date_time` |
| A time only                                            | `:time`                      | `field :opens_at, as: :time` |
| A colored status pill (map value → color)              | `:badge`                     | `field :status, as: :badge, options: {success: "done", warning: "pending"}` — display-only; add `show_on: :forms` to edit it with a select of the option values |
| A live status dot (loading/failed/success/neutral)     | `:status`                    | `field :state, as: :status, success_when: [:done], loading_when: [:running], failed_when: [:failed]` |
| A tag input / list                                     | `:tags`                      | `field :skills, as: :tags` |
| A star rating                                          | `:stars`                     | `field :rating, as: :stars` |
| A progress bar (slider on forms)                       | `:progress_bar`              | `field :progress, as: :progress_bar` |
| Editable flat JSON key/value pairs                     | `:key_value`                 | `field :meta, as: :key_value` — `suggestions: {"Content-Type" => ["application/json"]}` (or an array of keys, or a block) hints keys/values while editing and saves nothing on its own |
| Structured array data                                  | `:array`                     | `field :items, as: :array` |
| A code editor (syntax-highlighted)                     | `:code`                      | `field :snippet, as: :code, language: "javascript"` |
| The record id                                          | `:id`                        | `field :id, as: :id` |
| A hidden form value                                    | `:hidden`                    | `field :token, as: :hidden` |
| A section title between fields                         | `:heading`                   | `field :section, as: :heading` (layout, not a DB column) |
| A hover preview icon on the Index row                  | `:preview`                   | `field :preview, as: :preview` |
| A currency amount ⚠️                                    | `:money`                     | `field :price, as: :money, currencies: %w[USD EUR]` |
| A rich-text WYSIWYG editor ⚠️ (recommended)            | `:rhino`                     | `field :body, as: :rhino` |
| Basecamp's Lexxy editor (Action Text) ⚠️                | `:lexxy`                     | `field :body, as: :lexxy` |
| A GitHub-style Markdown editor ⚠️                       | `:markdown`                  | `field :body, as: :markdown` |
| A simpler Markdown editor ⚠️                            | `:easy_mde`                  | `field :notes, as: :easy_mde` |
| The Trix editor (ActionText)                           | `:trix`                      | `field :body, as: :trix` |
| A single file upload (ActiveStorage)                   | `:file`                      | `field :cv, as: :file` |
| Multiple file uploads                                  | `:files`                     | `field :docs, as: :files` |
| An uploaded avatar image                               | `:avatar`                    | `field :photo, as: :avatar` |
| A Gravatar from an email column                        | `:gravatar`                  | `field :email, as: :gravatar` |
| An image from a stored URL                             | `:external_image`            | `field :logo, as: :external_image` |
| A point on a map ⚠️                                      | `:location`                  | `field :coordinates, as: :location` |
| A geographic area on a map ⚠️                            | `:area`                      | `field :zone, as: :area` |

For anything relationship-shaped ("show the user's posts", "attach an author") use the **avo-associations** skill.

### The editor fields behave alike

`trix`, `rhino`, `lexxy`, `markdown`, `easy_mde`, `tip_tap` and `code` render different editors on forms but share one Show and form behavior, so switching between them doesn't change how records read:

- **On Show** the value is clipped to a short, faded preview with a `More content` link that expands it and a `Less content` link that collapses it back. Pass `always_show: true` to render the full value instead. `code` and `easy_mde` joined this in Avo **4.1.10** — before that they rendered in full.
- **On forms** the editor sits in a viewport that opens 20rem tall, scrolls its overflow, and can be dragged taller or shorter by its bottom-end handle. The height is remembered in the browser's local storage per mount path, resource/action and field. Change the two heights globally by defining `--avo-resizable-editor-default-height` and `--avo-resizable-editor-min-height` on `:root` in a stylesheet registered with Avo's asset manager — there is no per-field option.
- Since **4.1.10** the `code` field's `height:` option applies on Show only; on forms the resizable viewport wins.
- `code` wraps long lines by default. Pass `line_wrapping: false` to keep each line on one row (avo 4.5.28+; before that `false` still wrapped).

Which one to reach for: `rhino` for HTML rich text (or `lexxy` on Rails >= 8.0.2), `trix` for a zero-dependency default, `markdown` (Marksmith) for markdown, `code` for source. `tip_tap` is deprecated in favor of `rhino`.

## Key options

Every field accepts these common options (full list + types at the field-options-api page). Pass a literal value or, unless noted, a lambda. To give every field of a type the same options instead of repeating them, set `config.field_defaults` in the initializer (`{textarea: {rows: 3}}`, see the avo-admin-config skill); a field's own option wins.

- **`name`** — override the label (default is the model's attribute translation — `activerecord.attributes.<model>.<attr>`, then `attributes.<attr>` — else the humanized id). `field :is_available, as: :boolean, name: "Availability"`. For localized apps, translate via i18n instead of hardcoding.
- **Visibility** — `hide_on:`, `show_on:`, `only_on:`, `except_on:` take `:index`, `:show`, `:new`, `:edit`, `:preview` plus shorthands `:forms` (new+edit), `:display` (index+show), and `:all` (only for `hide_on`/`show_on`). Example: `field :notes, as: :textarea, hide_on: [:index, :show]`. The same field can be declared more than once, each for its own views; saving the form goes through the declaration the form shows, so its `attach_scope`, `update_using` and other save rules apply: `field :user, as: :belongs_to, only_on: :forms, attach_scope: -> { query.where(active: true) }` plus `field :user, as: :belongs_to, only_on: :display`.
- **`visible:`** — a lambda for conditional display. It can see `context` and `resource`; the record is `resource.record`. On create the record is `nil`, so **use safe navigation**: `visible: -> { resource.record&.published? }`.
- **`hide_if_blank:`** - hides the field in the given views while the value it shows is blank; prefer it over a `visible:` lambda that only checks presence. Takes `:index`, `:show`, `:edit`, `:new`, `:forms`, `:display` or `:all`, alone or in an array: `field :stripe_id, as: :text, hide_if_blank: :all`. It checks the value after the computed block and the view's formatter (`format_using` and the like) run, so a computed field or a formatted link with no column counts as filled, and it works app-wide through `config.field_defaults` (`{text: {hide_if_blank: :show}}`). Blank is Rails `blank?`, so a `false` boolean is hidden too, and so is a field whose block or formatter returns `nil` or `""`. On Index the column stays while any row on the page has a value. A blank field is also hidden on Edit, so it cannot be filled there.
- **`required:`** — adds an asterisk (cosmetic only on resource forms; Avo adds it automatically when the model has a presence validator). Real enforcement is model validation. In an action's modal an explicit `required:` also holds back Run until the field has a value (4.5.1+, see **avo-actions**).
- **`disabled:`** vs **`readonly:`** — both render the input disabled on forms. `disabled:` **also ignores the value on save** (safe against DOM tampering). On a save, `view` is the form that was submitted, `new` on create and `edit` on update, in the `disabled:` block and in `fields` alike (avo 4.5.13+), so `disabled: -> { view.new? }` and `disabled: view.edit?` both hold when the form is saved. Check `view.new?` there, never `view.create?`. A disabled `file`, `files` or `trix` field keeps its files too (avo 4.5.13+): no delete button, and upload or delete requests are refused when the Edit form disables it. A field no page shows takes no upload or delete request either (avo 4.5.17+): an upload needs a field the Edit form shows or, from avo 4.5.18, a `trix` editor Avo drew for that record and `attachment_key` (one a resource tool draws with `avo_edit_field`, or an action's field), a delete a delete button on the Show page or the Edit form. To allow deleting but not uploading, leave the field enabled and use the `upload_{FIELD}?` / `delete_{FIELD}?` policy methods. `upload_{FIELD}?` also refuses a file sent with a save or an action (avo 4.5.15+), and so a write through avo-api, avo-ai or avo-mcp_server. `readonly:` is UI-only — a user can re-enable it and submit; don't rely on it for protection.
- **`default:`** — pre-fills the New form (and action modals): `default: -> { Time.current }`.
- **`help:`** / **`label_help:`** — help text below the input (forms only) or below the label (every view). String or block; the block gets `record`, `resource`, `view`. Text unless the value is a safe string (4.5.1+; before that every string rendered as HTML): `link_to "Guide", url`, `safe_join(["By ", tag.strong(record.name)])`, or `.html_safe` on markup you wrote yourself, as in `help: "See <code>config/avo.rb</code>".html_safe`. Never call `.html_safe` on interpolated record text.
- **`tooltip:`** / **`label_tooltip:`** — hover bubble on the value (badge/text on Index and Show, the input on forms) or on the label (every view, plus the Index header, with an info icon as the cue). String or block; the block gets `record`, `resource`, `view`, `field`, and returning `nil` renders no tooltip. `record` is `nil` for `label_tooltip` on the Index header. Text unless the value is a safe string (`tag.strong(record.name)`, `safe_join`, `sanitize`); never call `.html_safe` on interpolated record text. Custom markup opts in with `**avo_tooltip_attributes(value)`, never a hand-written `data-tippy-allowHTML`. Prefer over `help:`/`label_help:` when the context matters only on demand: `tooltip: -> { "Revoked at #{record.revoked_at}" if record.revoked_at? }`.
- **`value_format:`** states what the stored value is written in, as short text, for a writer that never sees the form's editor. Avo AI's chat reads it before it proposes or saves a value, so an HTML field gets HTML and not Markdown. `trix` and `tiptap` state `"HTML"` and `easy_mde` states `"Markdown"` on their own (avo 4.5.20+). Set it on a field whose type states none (`rhino`, `markdown`, a custom type), or to say more: `field :body, as: :rhino, value_format: "HTML"`, `field :body, as: :trix, value_format: "HTML. Keep the existing tags."`. A plain string, not a lambda; the field's own value replaces its type's. It changes nothing in the panel, and it is sent to the AI model provider, so put no secret in it.
- **`placeholder:`** — placeholder for empty text-like inputs.
- **`autofocus:`** — puts the cursor in the field when the New/Edit form or an action modal opens: `autofocus: true`, or `autofocus: -> { view.new? }` for New only. In an action modal it replaces the default first-input focus; if several fields set it, the first one on the page wins. Honored by `text`, `textarea`, `number`, `password`, `select`, `status`, `boolean`, `code`, `easy_mde`, `area`, `external_image`, `file`, `files`, `progress_bar`, `country`, non-searchable `belongs_to` (a polymorphic one focuses its type select) and fields generated with `avo:field`; every other field ignores it. Only set it on one of those: in an action modal, a field that ignores it leaves nothing focused. A readonly/disabled field or one in a tab that isn't open can't take focus. It is also ignored in nested association forms, in reactive (`react_on`) re-renders, and in the action card of an Avo AI chat, which keep focus where the surrounding form or chat composer put it.
- **`sortable:`** — makes the Index column sortable. `true` for real columns; a `-> { query.order(...) }` lambda (receives `query` and `direction`) for computed fields.
- **Number `format:`** — formats `:number` fields on Index and Show with `:delimited`, `:percentage`, or `:human`; forms keep the raw number. A formatted number is end-aligned in tables, while a bare number stays start-aligned for identifier/year-shaped values. Rails i18n controls delimiters and separators. For money use the `:money` field, and for anything else `format_display_using:`.
- **Date and time `format:`** - Luxon tokens for `:date`, `:date_time` and `:time` on Index and Show: `field :starts_at, as: :date_time, format: "dd LLL yyyy HH:mm"`. To change every field at once, set `config.date_format`, `config.date_time_format` or `config.time_format` in the initializer (see the avo-admin-config skill); a field's own `format:` wins. New and Edit use `picker_format` with flatpickr tokens, which the config options don't touch.
- **`format_using:`** — reshape the displayed value. **Runs on form views too**, so branch on the view when the form should stay editable: `format_using: -> { view.form? ? value : value.upcase }`. View-scoped variants exist (`format_display_using`, `format_index_using`, `format_show_using`, `format_form_using`, …) — the most specific one wins, they don't chain. Rails view helpers are callable directly inside the block — `-> { number_to_currency(value) }`, no `view_context` receiver.
- **`update_using:`** — parse the raw form `value` before it's saved.
- **`nullable:`** / **`null_values:`** — store empty input as `NULL` (optionally define which values count as null).
- **`copyable:`** — clipboard icon on Show/Index. Copies the **displayed** (formatted) value.
- **`inline_edit:`** — `false` keeps the field out of inline editing, on Index and Show, on a resource with `self.inline_edit = true`. It does not turn inline editing on.
- **`always_show:`** — editor fields only (`trix`, `rhino`, `lexxy`, `markdown`, `easy_mde`, `tip_tap`, `code`). `true` renders the full value on Show instead of the collapsed preview. Defaults to `false`.
- **`link_to_record:`** — make the Index cell a link to the record. Only on `:id`, `:text`, `:number`, `:date`, `:date_time`, `:time`, `:gravatar`, `:file`, `:external_image`, and `belongs_to`.
- **`as_html:`** — `:text` only. Renders the value as HTML on Index and Show (forms unchanged). A plain string goes through Rails' `sanitize` first (avo 4.5.3+), which drops scripts, event handlers, `iframe` and the `style`/`target`/`data-*` attributes; a safe string renders as is. Build links with `link_to`/`safe_join` in the block, `.html_safe` only markup you wrote, never a string that interpolates record data.
- **`lightbox:`** — `:file` and `:files` only. On Show, images open in an in-page lightbox (prev/next, arrow keys, Escape, a link to the original) by default; `lightbox: false` renders the plain image. Non-image files are unaffected.
- **`key:`** - `:file` and `:files` only. The Active Storage blob key a file uploaded through the form is stored under, instead of a random token: a string, or a block with `record`, `resource`, `field` and the uploaded `file`, run once per file. A blank result keeps the random key. Keys are unique: a taken key, a re-upload of the same name included, shows "has already been taken" on the field and saves nothing, so add a random segment, and sanitize the browser-supplied filename (`"posts/#{SecureRandom.base36(8)}/#{ActiveStorage::Filename.new(file.original_filename).sanitized}"`). `record.to_param` is nil on New. Direct uploads and Media Library picks keep their key.
- **`for_attribute:`** — back the field with a different attribute than its id (lets you show one column two ways).
- **`width:`** / **`stacked:`** — column width (`25/33/50/66/75/100`; any value <100 auto-stacks) and label-above-value layout. `stacked:` on the field wins everywhere, so `stacked: false` opts out of the auto-stacking and of sidebars/preview stacking too.
- **`html:`** — attach `style`/`classes`/`data` to the field's wrapper/label/input per view (e.g. allow wrapping on Index: `html: {index: {wrapper: {classes: "whitespace-normal"}}}`). `attributes:` takes a Hash of any other HTML attributes (`html: {edit: {input: {attributes: {maxlength: 3, autocapitalize: "characters"}}}}`, or `attributes(...)` in the block notation). Avo forms are `novalidate`, so `pattern` and `required` don't stop a submit; validate on the model. On inputs it reaches the native controls (text, textarea, number, password, select, badge, country, status, external_image, boolean, boolean_group, checkbox_list, radio, location, hidden, progress_bar, file, files, and a non-searchable belongs_to) and the stars field's star group, not date pickers or rich editors. A key the element sets from a field option (`placeholder`, `disabled`, `min`/`max`/`step`, `accept` and the like) always comes from that option, even when it is unset, so set those as field options. `class`/`style`/`data` and `data-*` stay with their own keys, and `id`, `name`, `value`, `type`, `checked`, `multiple`, `form` and `required` are dropped (use `aria-required`). In the block notation the most specific level wins (`edit { input { ... } }` over `input { ... }` over the field-wide call). See the html page.

### Computed (block) fields

When the value isn't a stored column, pass a block. Inside it you have `record`, `resource`, and `view`:

```ruby
field "Full name", as: :text do
  "#{record.first_name} #{record.last_name}"
end

field "Has posts", as: :boolean do
  record.posts.any?
end
```

Block fields render **only on Index and Show** (they have no input) and **can't use `sortable: true`** (pass a sort lambda instead). Give them an explicit label string as the first argument.

### Layout inside `def fields`

The same method arranges fields. Use `panel`/`card` to group, `sidebar` (inside a panel) for compact fields, `tabs`/`tab` for tabbed sections, `header` to reposition the page chrome, and per-field `width:` for multi-column rows. This overlaps page-level layout — see the fields-layout docs page before building complex structures.

```ruby
def fields
  field :id, as: :id
  panel title: "Details" do
    field :first_name, as: :text, width: 50
    field :last_name,  as: :text, width: 50
    sidebar do
      field :active, as: :boolean, only_on: :show
    end
  end
end
```

### Field discovery

To auto-generate fields from the model instead of listing them, call `discover_columns` (columns, rich text, tags) and `discover_associations` (attachments, relationships). Scope with `only:`/`except:`, and pass any other keyword to forward it to every discovered field:

```ruby
def fields
  discover_columns only: [:title, :body, :published_at]
  discover_associations except: [:audit_logs]
end
```

## Gotchas

- **Gem-gated types break without their companion gem** (the field silently fails to render or raises). If the user asks for one, tell them to add the gem:
  - `:rhino` → `gem "avo-rhino_field"`
  - `:lexxy` → `gem "avo-lexxy_field"` (Basecamp's Lexxy editor for Action Text; needs Rails >= 8.0.2)
  - `:markdown` → `gem "marksmith", ">= 1.0.2"` + `gem "commonmarker"`. With an older Marksmith, `commonmarker` 3 drops tables, autolinks, strikethrough, task lists and hard breaks from the preview and Show view (a table renders as one paragraph of `|` text).
  - `:money` → `gem "avo-money_field"` + `gem "money-rails", "~> 1.12"` (and `monetize :price_cents` on the model)
  - `:location` / `:area` → `gem "mapkick-rb"` (**not** `mapkick`). No API key needed — Avo defaults these maps to [OpenFreeMap](https://openfreemap.org), switchable with `config.map_view = {styles: …}`. Set `MAPBOX_ACCESS_TOKEN` only to use Mapbox styles, and for `:location` with `static: true` (which also needs `gem "mapkick-static"` and is Mapbox-only). Preview always renders a static map, so it carries the same Mapbox requirement even when `static:` is unset.
  - Reactive fields (`react_on:`) → `gem "avo-reactive_fields"`
  - Some of these gems live on the `packager.dev` source — point the user to the Avo 4 upgrade guide's gems section.
- **`tip_tap` is deprecated** — use `:rhino` for a WYSIWYG editor.
- **`always_show` on `markdown` needs `marksmith` >= 0.6.0.** The collapsed preview is rendered by the Marksmith editor itself; on older versions the field always shows its full content and the option has nothing to do.
- **`markdown` was renamed.** The old `markdown` field is now `easy_mde`; the new `markdown` is the Marksmith editor. Don't confuse them.
- **`required:` and `readonly:` are cosmetic on resource forms.** Enforce with model validations (`validates :x, presence: true`) and use `disabled:` when you need the value ignored on save. An action's modal is the exception for an explicit `required:`: it won't run while that field is empty.
- **`format_using:` runs on form views too** — return the raw `value` when `view.form?` so the input stays editable, or use a `format_display_using:`/`format_*_using:` variant.
- **Number `format:` is display-only** — prefer `field :population, as: :number, format: :delimited` to a custom delimiter proc; a supplied `format_display_using:` or view-specific formatter still wins.
- **Computed block fields** show only on Index/Show and can't be `sortable: true`.
- **`visible:` lambdas see `resource.record == nil` on create** — always safe-navigate (`resource.record&.foo`).
- **Long `select` lists:** `searchable: true` lets the user type to narrow the choices, with a single or `multiple: true` select and with `options:`, `grouped_options:` or `enum:`. The choices still load with the form, so it suits hundreds, not a whole table: past 500 the list shows the first 500 and typing finds the rest. A single pick can be cleared only when the field has a blank choice (`include_blank:`). Your own JavaScript can replace the select's options or disable it, but after setting `select.value` alone the box keeps showing the previous choice. This is not the `searchable:` of association fields, which needs `avo-advanced_search`.
- **`select` takes exactly one of `options:`, `grouped_options:`, or `enum:`** — never combine them.
- **Fields an external tool submits must still be declared.** If a resource tool renders the input, keep the field with `hide_on: :forms` and draw the input with `avo_edit_field`, so Avo can parse and save the value. A save skips a field its form hides unless the tool drew it that way; a hand-written input for it (`form.text_field`) needs `self.extra_params`.
- **`badge` vs `status`:** `badge` maps arbitrary values to colored pills (`options:`); `status` is a live indicator with `success_when:`/`loading_when:`/`failed_when:` arrays (everything else → neutral).

## Report

After editing, tell the user:

- The file and method you changed (`app/avo/resources/<model>.rb` → `def fields`).
- Each field added/changed: column, `as:` type, and any notable options.
- Any gem or ENV var they must add for a gated type, and any model change needed (validation for `required`, `monetize` for money, an enum for an enum-backed select).
- Which views the field now appears on, if you set visibility.
