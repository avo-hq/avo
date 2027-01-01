---
name: avo-resources
description: Generate an Avo CRUD resource from a Rails model and configure resource-level behavior in `app/avo/resources/<name>.rb` plus its controller. Use when the user wants to generate an Avo resource, add a model to the admin panel, expose a table in the admin, set a resource's title/description/icon/cover/avatar or discreet info, fix ActionDispatch::MissingController, avoid N+1 with includes, tune sort/pagination/index query, let people edit values inline on Index or Show, build an array (non-DB) resource, or map multiple resources to one model.
allowed-tools: Read, Edit, Write, Glob, Grep, Bash, WebFetch
metadata:
  requires-gem: none — Community
---

> **These instructions ship inside the `avo` gem this app has locked, so they describe the version you are actually running.** Where they contradict what you already know about Avo, follow them — your training data is not versioned with the gem.

# Avo Resources

An Avo **resource** turns one Rails model into a full CRUD admin interface — index, show, new, edit, delete — configured from a single Ruby file at `app/avo/resources/<name>.rb`. Think of it as the admin-side counterpart to the model: the model defines the data, the resource defines how Avo displays and manages it. Every resource is a class like `Avo::Resources::Post < Avo::BaseResource`, and **each resource must be paired with a controller** at `app/controllers/avo/<name>s_controller.rb` (e.g. `Avo::PostsController < Avo::ResourcesController`). The generator creates both for you. Resource-level options are class attributes (`self.title`, `self.includes`, …) declared at the top of the file; the fields themselves go in `def fields`, and associations are just fields too — those two are documented in the sibling **avo-fields** and **avo-associations** skills, not here.

## Docs

Authoritative docs — fetch on demand rather than guessing, and verify every option name against the docs or the app's installed Avo source before writing it:

- Docs map (start here to discover pages): https://docs.avohq.io/4.0/docs-map.md
- Resources guide: https://docs.avohq.io/4.0/resources.md — API reference: https://docs.avohq.io/4.0/resources-api.md
- Cover & avatar: https://docs.avohq.io/4.0/cover-and-avatar.md
- Discreet information: https://docs.avohq.io/4.0/discreet-information.md
- Callouts: https://docs.avohq.io/4.0/callouts.md (API reference: https://docs.avohq.io/4.0/callouts-api.md)
- Array resource: https://docs.avohq.io/4.0/array-resource.md
- Single Table Inheritance (guide): https://docs.avohq.io/4.0/guides/single-table-inheritance.md
- Custom errors / validation display: https://docs.avohq.io/4.0/custom-errors.md

## When this applies

**Explicit (Avo named):** "generate/create an Avo resource", "add a resource for `Order`", "configure the `Post` resource", "set the resource title/description/icon", "add a cover photo / avatar to the resource", "make an array resource", "register two resources for one model", "STI resource".

**Implicit (Rails-shaped, no mention of Avo):** "add the `Invoice` model to the admin", "expose the `orders` table in the admin panel", "show these records in Avo but they don't come from a table", "the admin is showing the wrong resource for `User`", "I get `ActionDispatch::MissingController` when I open a resource", "the index is doing N+1 queries", "sort the admin list by `position`", "let admins look up records by slug instead of id", "the admin count query is too slow on a huge table".

## Workflow

### 1. Generate the resource (and its controller)

For an existing model, generate the resource directly. **This also auto-generates the paired controller** — the resource generator invokes `avo:controller` for you:

```bash
bin/rails generate avo:resource post
```

That writes `app/avo/resources/post.rb` and `app/controllers/avo/posts_controller.rb`. If the model already has columns and associations, matching `field` lines are filled in automatically. The resource also carries a commented `self.external_link = -> { main_app.<model>_path(record) }`: uncomment and adjust it rather than adding a second one.

Other generation modes:

```bash
# One resource + controller for every ActiveRecord model in the app
bin/rails generate avo:resource --model-class post   # secondary resource on the Post model → sets self.model_class = "Post"
bin/rails generate avo:all_resources                 # scans app/models, skips abstract/PORO/form objects
bin/rails generate avo:resource Galaxy::Planet       # namespaced → app/avo/resources/galaxy/planet.rb + Avo::Galaxy::PlanetsController
bin/rails generate avo:resource Movie --array        # in-memory (non-AR) resource, see step 6
```

When you scaffold the model itself, the Avo resource **and** controller are generated alongside the standard Rails files:

```bash
bin/rails generate model car make:string mileage:integer          # also creates Avo::Resources::Car + Avo::CarsController
bin/rails generate model car make:string mileage:integer --skip-avo-resource  # opt out
```

**MissingController gotcha:** every resource needs its controller. If the controller file is missing (deleted, or the resource was hand-written), opening the resource raises `ActionDispatch::MissingController`. Generate the missing one:

```bash
bin/rails generate avo:controller post
```

To make generated controllers inherit from a shared base (e.g. one that adds authentication), pass `--parent-controller` on either generator, or set it once in the initializer:

```bash
bin/rails g avo:resource city --parent-controller Avo::BaseResourcesController
```

```ruby
# config/initializers/avo.rb
Avo.configure do |config|
  config.resource_parent_controller = "Avo::BaseResourcesController" # default: "Avo::ResourcesController"
end
```

### 2. Fill in fields and associations

The generated file has a `def fields` block. Adding, ordering, and configuring fields — and association fields like `belongs_to`/`has_many` — is the job of the **avo-fields** and **avo-associations** skills. Don't re-derive that here; a minimal resource looks like:

```ruby
# app/avo/resources/post.rb
class Avo::Resources::Post < Avo::BaseResource
  self.includes = []

  def fields
    field :id, as: :id
    field :name, as: :text
    field :body, as: :textarea
    field :user, as: :belongs_to   # ← see avo-associations
  end
end
```

### 3. Set the record's display identity

Avo guesses a record's display name from `name`, `title`, then `label`, falling back to `id`. Override with `self.title` (a Symbol pointing at an attribute/getter, or a block with `record`/`resource`):

```ruby
class Avo::Resources::Comment < Avo::BaseResource
  self.title = :slug
  # or a computed block:
  self.title = -> { ActionView::Base.full_sanitizer.sanitize(record.body).truncate(30) }
end
```

With `avo-authorization` 4.5.4+, the AI assistant doesn't run a title block once the record's policy restricts any field there: it names the record by its id. Point `self.title` at an attribute or a model method when the assistant should still get a name. The panel and the API still run the block.

Add a message under the resource name with `self.description`, the sidebar icon with `self.icon`, a tint for that icon with `self.color`, and an image with `self.avatar` (small, on show/forms) or `self.cover` (banner):

```ruby
class Avo::Resources::User < Avo::BaseResource
  self.description = "These are the users of the app."
  self.icon = "tabler/outline/user"
  self.color = :purple
  self.avatar = { source: :avatar, visible_on: [:show, :forms] }
  self.cover  = { source: :cover_photo, size: :md, visible_on: [:show] }
end
```

Avo also resolves `description` below the resource's translation key — `avo.resource_translations.user.description` supplies the User resource description. Per the cascade, the locale file **wins** and `self.description` is the fallback, so an app can keep an English default in code and translate over it — **avo-i18n**. Skip that locale key on a resource whose `self.description` is a block reading `record`/`view`: a resolved translation is a static string and replaces the block wholesale.

- `self.description` is rendered as **raw HTML** — never feed it user-editable data (stored-XSS risk). A block gets `record`, `resource`, `view`, `current_user`, `params`.
- `self.color` takes a Symbol or String from Avo's palette — `red`, `orange`, `amber`, `yellow`, `lime`, `green`, `emerald`, `teal`, `cyan`, `sky`, `blue`, `indigo`, `violet`, `purple`, `fuchsia`, `pink`, `rose`. It tints the icon **stroke only** (label and hover/active backgrounds stay neutral), adapts to light and dark themes, and an unknown name silently renders the neutral icon. The tint follows the resource to its breadcrumb initials chip and, with Advanced Search installed, to the resource group headers in global search results. A `color:` on the menu entry overrides it.
- `self.cover`/`self.avatar` were named `cover_photo`/`profile_photo` in Avo 3. A **Symbol** `source:` renders nothing for unpersisted (new) records — use a block if you want a placeholder on `new`/`index`.

Surface small metadata (timestamps, id, a badge/link) next to the title without spending a field, via `self.discreet_information`:

```ruby
class Avo::Resources::Post < Avo::BaseResource
  self.discreet_information = [
    :timestamps,
    { as: :badge, text: -> { record.published_at ? "Published" : "Draft" } }
  ]
end
```

An item's `url` and `self.external_link` link only when the value is a path or an `http`, `https`, `mailto` or `tel` URL. Any other scheme, such as a `javascript:` value stored in a record's column, renders without the link.

Show a notice above the records (a migration in progress, a record that needs attention, a link to billing) with `self.callouts`. Each Hash takes `type` (`:info` default, `:success`, `:warning`, `:error`), `title`, `body`, `icon` (`false` drops it), `url`, `target`, `visible` and `component`; every value except `component` can be a block that gets `record`, `resource` and `view`:

```ruby
class Avo::Resources::Project < Avo::BaseResource
  self.callouts = [
    {
      type: :warning,
      title: "This project has no owner",
      body: -> { tag.span("Assign one before #{record.started_at.to_date}.") },
      visible: -> { view.show? && record.user.blank? },
      url: -> { avo.edit_resources_project_path(record) }
    }
  ]
end
```

They render on Index, Show, New and Edit, never in association or array panels or in a form opened in a modal. `record` is `nil` on Index, so guard blocks with `view` or `record&.`. An unknown `type` raises.

- `title` and `body` are text unless the value is a safe string. Build markup with `tag`, `safe_join` or `render`, never `.html_safe` on a string that interpolates record data.
- With a `url` the whole callout is one link, so keep links out of its `body`. A `url` string links only when it is a path or an `http`, `https`, `mailto` or `tel` URL. Anything else, such as a `javascript:` value from a record column, renders the callout without the link.
- `component:` swaps the built-in `Avo::CalloutComponent` for your own (class or name). It is called with `type:`, `title:`, `body:`, `icon:`, `url:`, `target:` and `resource:`, and later versions may add keywords, so subclass `Avo::CalloutComponent` or accept `**options`.

### 4. Tune index performance and behavior

Eager-load associations and attachments to kill N+1 on the index:

```ruby
class Avo::Resources::Post < Avo::BaseResource
  self.includes = [:user, :tags]        # associations, Index view
  self.attachments = [:cover_photo]     # Active Storage attachments, Index view
  # self.single_includes / self.single_attachments do the same on Show/Edit only
end
```

The Index table already preloads what its own cells read, for the records on the page: a `tags` field's association (avo 4.5.27) and a `file` or `files` field's attachments (avo 4.5.28). The options still carry everything Avo cannot see - computed fields, `self.avatar`, `row_options`, custom components - and every other view type, the grid view included. One `tags` case is left out on purpose: a tag association ordered on the join table (`acts_as_ordered_taggable_on`) still queries per row, because any preload loses the tag order. `self.includes` loses it too, so list that association only when the order does not matter.

`single_includes` applies only to the one record Show/Edit loads, so list what the parent's own fields read (a computed field walking `line_items: :product`). A `has_many` / HABTM field loads its table in a separate request, as the associated resource's Index: put what that table shows in the **associated** resource's `self.includes`, not the parent's `single_includes` (Bullet flags it there as unused). The exception is a `nested` field on Edit, which renders from the record `single_includes` loaded.

Control the default sort, drop a model `default_scope` on index, or teach Avo to find records by something other than `id`:

```ruby
class Avo::Resources::Task < Avo::BaseResource
  self.default_sort_column = :position         # needs no field (4.5.11+); header sorting still needs a `sortable` field
  self.default_sort_direction = :asc            # :asc | :desc (default :desc)
  self.index_query = -> { query.unscoped }      # receives `query`, returns modified query
end

class Avo::Resources::Post < Avo::BaseResource
  # For slug/custom to_param lookups. `id` is an Array in batch contexts (bulk actions) → return a collection there.
  self.find_record_method = -> {
    id.to_i == 0 ? query.find_by!(slug: id) : query.find(id)
  }
end
```

FriendlyId is detected automatically (no `find_record_method` needed); prefixed_ids and hashid-rails work out of the box. On huge tables, skip the count with `self.pagination = { type: :countless }`.

Keep an Index fresh without reloading the page (orders coming in, jobs changing status):

```ruby
class Avo::Resources::Order < Avo::BaseResource
  self.index_refresh_every = 30.seconds   # seconds or a Duration; nil/false/0 = off (default)
  # Block form gets `parent_record`/`parent_resource` (nil on the resource's own Index):
  # self.index_refresh_every = -> { 30.seconds if parent_record.nil? }
end
```

Only the records reload, keeping the search, filters, sort, page and sideways scroll; association panels listing the resource refresh too. Table and grid views only: map and plugin view types (calendar) never refresh. A reload waits while the list isn't visible (background browser tab, inactive page tab), rows are selected, a menu in the list is open, a row is picked with the arrow keys, text in the list is selected, or something in the list is marked `aria-busy="true"` (avo-record_reordering does this while a row is dragged; a custom control in a row can do the same to hold reloads while it works). Each reload is a request, so a visible refreshing Index keeps the session alive (Devise `timeoutable` never fires).

### 5. Control the save flow and error display

```ruby
class Avo::Resources::Comment < Avo::BaseResource
  self.confirm_on_save = true          # ask before persisting
  self.after_create_path = :index      # :show (default) | :edit | :index
  self.after_update_path = :edit
  # self.devise_password_optional = true  # Devise: allow updating a user without a password
end
```

Validation and errors need **no Avo config** — Avo runs your model's validations on every write. Anything you add via `errors.add` stops the action and shows the message:

- `errors.add(:age, "must be over 18.")` → inline under the `age` field.
- `errors.add(:base, "…")` (or an error whose attribute has no field on the form) → alert banner at the top.
- Non-validation exceptions during save/destroy (FK constraint on delete, `after_save` failure) are caught, added as a `:base` alert, and shown gracefully instead of 500-ing. Developers additionally see the backtrace (gated on `Avo::Current.user_is_developer?`).
- **Delete confirmation names dependents**. Nothing to configure: Avo reads the model's `dependent:` associations and adds "This will also delete 3 books and 12 reviews." under "Are you sure?", only for users allowed to delete. `:destroy`/`:destroy_async` are followed down every level; `:delete`/`:delete_all` are counted but not followed; `:nullify`, `:restrict_with_*`, DB `ON DELETE CASCADE`, `through`, polymorphic `belongs_to` and composite keys are not counted. A custom `confirmation_message` on `delete_button` is kept, with the line below it.

### 6. Array (non-database) resources

For structured data that isn't backed by a table, generate with `--array`. The class extends `Avo::Resources::ArrayResource` and returns data from `records` (array of hashes, AR objects, an `ActiveRecord::Relation`, or `StoreModel` instances):

```ruby
# app/avo/resources/movie.rb
class Avo::Resources::Movie < Avo::Resources::ArrayResource
  def records
    [
      { id: 1, name: "The Shawshank Redemption", release_date: "1994-09-23" },
      { id: 2, name: "The Godfather", release_date: "1972-03-24" }
    ]
  end

  def fields
    field :id, as: :id
    field :name, as: :text
    field :release_date, as: :date
  end
end
```

For a source that can return one page by itself (a cache, a search index, a store of the app's own), fetch only the page shown. Inside `records`, `page` and `per_page` are the index's page and page size (`nil` outside an index). Return `{records:, count:}` (that page and the total across pages) and Avo shows the page as it is instead of slicing it. Also set `find_record_method`: Avo holds only that page, so show, edit and actions on selected rows find their record through it. It may return a hash. An `as: :array` field's block gets the same `page` / `per_page` and can return the same hash.

```ruby
class Avo::Resources::Bookmark < Avo::Resources::ArrayResource
  self.find_record_method = -> { BookmarkStore.find(id) }

  def records
    {records: BookmarkStore.page(page, per: per_page), count: BookmarkStore.count}
  end
end
```

"Select all matching" is hidden on such a resource, since only one page is loaded.

Array resources are read-only by default. To add create, edit and delete, set `self.writable = true` and define `save_record` and `destroy_record` on the resource. Avo fills the record from the form, but array records have no `save!` or `destroy!`:

```ruby
class Avo::Resources::Bookmark < Avo::Resources::ArrayResource
  self.writable = true

  def records = BookmarkStore.all # array of hashes with an :id

  # Create and update. Set the id on a new record: Avo redirects to it.
  def save_record(record)
    record.id = BookmarkStore.save(id: record.id, title: record.title)
  end

  def destroy_record(record)
    BookmarkStore.destroy(record.id)
  end
end
```

Both report success through their return value: return something truthy, or raise to fail. No controller code is needed, so the same two methods serve the panel and the REST API.

The form's params are scoped under the resource name (`bookmark[title]`). The policy still decides who can create, edit and delete.

Array resources are **Beta**: sorting is not supported, and the array is rebuilt on every request (cache inside `records` if it gets heavy, or paginate at the source as above). For external-API-backed data, use an [HTTP Resource](https://docs.avohq.io/4.0/http-resource.md), not an array resource.

### 7. Sidebar, shortcuts, external links, and multiple resources per model

```ruby
class Avo::Resources::TeamMembership < Avo::BaseResource
  self.visible_on_sidebar = false      # hide from the auto-generated menu (not the menu editor)
  self.hotkey = "g m"                  # keyboard shortcut to the Index view
  self.external_link = -> { main_app.team_membership_path(record) }  # button to a public page
end
```

When **two resources map to the same model**, Avo picks one alphabetically wherever it needs a default (associations, links) — often the wrong one. Pin the default with `model_resource_mapping`, and point specific associations elsewhere with `use_resource` (an avo-associations concern):

```ruby
# config/initializers/avo.rb
Avo.configure do |config|
  config.model_resource_mapping = { "User": "Avo::Resources::User" }
end
```

For STI, send index clicks to the child record with `self.link_to_child_resource = true` on the parent resource; set `self.model_class` on any resource whose model can't be inferred from the class name.

## Key options

| Option | Does | Tiny example |
| --- | --- | --- |
| `self.title` | Record display name | `self.title = :name` |
| `self.description` | Message under the name (raw HTML!) | `self.description = "App users."` |
| `self.icon` | Sidebar icon | `self.icon = "tabler/outline/user"` |
| `self.color` | Tint for that icon (palette name) | `self.color = :purple` |
| `self.avatar` / `self.cover` | Small photo / banner | `self.cover = { source: :cover_photo, size: :md }` |
| `self.discreet_information` | Metadata by the title | `self.discreet_information = :timestamps` |
| `self.callouts` | Notices above the records | `self.callouts = [{ type: :info, title: "Synced nightly" }]` |
| `self.model_class` | Model when not inferable / secondary resource | `self.model_class = "Delayed::Job"` |
| `self.includes` / `self.attachments` | Eager-load on Index (N+1) | `self.includes = [:user, :tags]` |
| `self.default_sort_column` / `_direction` | Index sort | `self.default_sort_column = :position` |
| `self.index_query` | Base Index query (drop default_scope) | `self.index_query = -> { query.unscoped }` |
| `self.find_record_method` | Lookup by slug/custom id | `-> { query.find_by!(slug: id) }` |
| `self.pagination` | Skip count on big tables | `self.pagination = { type: :countless }` |
| `self.index_refresh_every` | Reload the Index records on a timer | `self.index_refresh_every = 30.seconds` |
| `self.inline_edit` | Edit a value in its Index table cell, or in place on Show. Policies, validations, `update_using`, `confirm_on_save` and `save_record` apply as on Edit; `after_update_path`, `update_success_action`/`update_fail_action` and a field's `react_on` do not run. Builds the Edit fields for every row, so the page renders slower. Not in association tables, `has_one` panels, grid or map | `self.inline_edit = true` (default `config.inline_edit`, `false`) |
| `self.confirm_on_save` | Confirm dialog before save | `self.confirm_on_save = true` |
| `self.after_create_path` / `_update_path` | Post-save redirect | `self.after_create_path = :index` |
| `self.visible_on_sidebar` / `self.hotkey` | Menu presence / shortcut | `self.visible_on_sidebar = false` |
| `self.external_link` | Button to a public URL | `-> { main_app.post_path(record) }` |
| `self.link_to_child_resource` | STI: jump to child on click | `self.link_to_child_resource = true` |
| `config.buttons_on_form_footers` | Save/Back in form footer (initializer, global) | `config.buttons_on_form_footers = true` |
| `config.warn_on_unsaved_changes` | Confirm before leaving a New/Edit form with unsaved changes (initializer, global, on by default) | `config.warn_on_unsaved_changes = false` |

Search (`self.search`), grid/map view types, record reordering, and i18n live on their own docs pages — reach for the docs map when a request touches those.

## Gotchas

- **Every resource needs a controller.** A missing controller → `ActionDispatch::MissingController` on open. Generate it with `bin/rails g avo:controller <name>`. The resource generator does this automatically; hand-written resources don't.
- **`self.description` is raw HTML.** Never interpolate user-editable content into it — stored XSS. Tooltips such as `title:` in discreet information are text unless the value is a safe string, so build HTML with `tag` or `sanitize`, never `.html_safe` on record text.
- **Cover/avatar renamed in Avo 4.** It's `self.cover` / `self.avatar` now, not `cover_photo` / `profile_photo`. A Symbol `source:` shows nothing for unpersisted records — use a block for a placeholder.
- **Two resources, one model → wrong one wins.** Avo resolves the default alphabetically. Set `config.model_resource_mapping` and/or `use_resource:` on associations.
- **Secondary / namespaced / oddly-named resources need `self.model_class`** (or the matching namespace) or Avo can't infer the model. Namespaced resources whose namespace matches the model's namespace infer automatically.
- **Array resources are Beta:** no sorting, and `records` re-runs every request. Cache inside `records` for large sets, or move to an HTTP Resource.
- **`find_record_method` in batch contexts:** `id` arrives as an Array for bulk actions — return a collection (`query.where(...)`) in that branch, not a single record. For every id that branch doesn't return (it raised, as `query.find(id)` does when one record was deleted between selection and submit, or it takes one id at a time), Avo retries the **scalar** branch once per id and drops the ones that are gone — so keep the scalar branch able to handle every id the array branch receives. In a batch, a custom finder's records are kept only when `query` also holds them, so ignoring it can't reach past the policy scope; a single lookup (Show, Edit, `belongs_to`) uses the finder's answer as-is, so keep reading through `query`. In your own code, `Avo::Resources::Post.find_records(ids, query:)` does the same lookup: one entry per id, in order, `nil` where none.
- **`default_sort_column` ignored for some users?** When the policy withholds that column's field from a user, their Index and the API's list order by `created_at` (`avo-authorization` 4.5.4+). A default column no field declares is unaffected.
- **`visible_on_sidebar` only affects the auto-generated menu.** If the app uses the menu editor, control visibility in its `visible` block instead.
- **System specs that leave an edited form without saving now meet a confirmation dialog.** `config.warn_on_unsaved_changes` is on by default — accept the dialog with `accept_custom_alert { ... }` from `Avo::TestHelpers`, or set the option to `false` in the test environment.
- **Don't re-invent fields/associations here.** Field DSL is the avo-fields skill; `belongs_to`/`has_many`/`use_resource` is avo-associations.
- **Verify before writing.** Option names drift between versions — check the docs URLs above or the app's installed Avo source rather than trusting memory.

## Report

When done, tell the user:

- Which resource file(s) and controller file(s) you created or edited (full paths), and the generator command(s) run.
- The model each resource maps to, and any `self.model_class` / `model_resource_mapping` you set to disambiguate.
- The resource-level options you configured (title, includes, sort, pagination, etc.) and why.
- Anything still needed for the resource to work: run pending migrations, generate a missing controller, define fields (avo-fields) or associations (avo-associations), or add a policy if authorization is enabled.
- Note when a resource is an array/Beta resource or has multiple resources per model, so the user knows the limitations.
