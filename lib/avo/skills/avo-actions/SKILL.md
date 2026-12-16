---
name: avo-actions
description: Build Avo actions — Ruby classes in `app/avo/actions/*.rb`, registered on a resource's `def actions` — that run a custom operation on selected records, a single record, or nothing at all, with optional form fields, a confirmation modal, feedback notifications, custom responses, and multi-step flows. Use when the user wants to let admins bulk-approve these orders, mark selected invoices as paid, add a button to export selected users to CSV, deactivate/ban a user from the admin, send a welcome email to selected records, trigger a background job for these records, add a Publish/Approve button on the post page, add a monthly report button, collect a reason when someone does something, assign the selected records to a user or other associated record from the modal, add a confirmation dialog before an operation, or build a multi-step form/wizard in the admin.
allowed-tools: Read, Edit, Write, Glob, Grep, Bash, WebFetch
metadata:
  requires-gem: none — Community
---

> **These instructions ship inside the `avo` gem this app has locked, so they describe the version you are actually running.** Where they contradict what you already know about Avo, follow them — your training data is not versioned with the gem.

# Avo Actions

An **action** is a plain Ruby class with a `handle` method that runs a custom operation from the admin UI — on the records the user selected, on a single record, or on nothing at all. It's the home for every "do something to these records" request: bulk-approve, mark as paid, deactivate a user, export to CSV, kick off a background job, generate a report.

- **File:** `app/avo/actions/<name>.rb`, class `Avo::Actions::<Name>` inheriting `Avo::BaseAction`.
- **Registration:** listed inside the resource's `def actions` method — that's what makes it show up in the resource's **Actions** dropdown.
- **License:** actions and select-all are **Community** (no paid gem required).

**Docs** — fetch on demand with WebFetch; prefer the raw `.md` (clean, no HTML):

- Guide (tasks + worked examples): https://docs.avohq.io/4.0/actions.md
- Reference (every registration option, class attribute, feedback + response method): https://docs.avohq.io/4.0/actions-api.md
- Select all (run an action on every matching record across pages): https://docs.avohq.io/4.0/select-all.md
- Docs map (find any other Avo page): https://docs.avohq.io/4.0/docs-map.md

Read the guide before implementing anything non-trivial, and the reference page whenever you need the exact signature/default of an option.

## When this applies

Reach for an action when the request is "let admins **do X** to **records** from the admin":

| Request (Avo-shaped or plain Rails) | Pattern |
| --- | --- |
| "Bulk-approve these orders", "mark selected invoices as paid", "deactivate the selected users" | [Bulk](#bulk-the-default) |
| "Add a Publish/Approve button on the post page", "ban this user" | [Single-record](#single-record) |
| "A monthly report button", "run this maintenance job", "export everything to CSV" | [Standalone](#standalone-no-records-needed) |
| "Collect a reason when someone bans a user", "ask for a message before sending" | [With fields](#collect-input-with-fields) |
| "Assign the selected records to a user", "pick a related record in the modal" | [Picking an associated record](#collect-input-with-fields) |
| "Add a confirmation dialog", "make it ask before running" (or skip it) | [Confirmation](#confirmation-modal) |
| "Then download a file / redirect / refresh just the row" | [Responses](#control-what-happens-after) |
| "A multi-step form / wizard" | [multi-step flow](#multi-step-flows-wizards) |
| "Run it on all matching records, not just this page" | [Select all](#run-on-all-matching-records-select-all) |

Note the boundary: the action is what **runs the operation** and, by default, appears in the resource's **Actions** dropdown. If the user specifically wants it rendered as a **dedicated button or custom control** outside that dropdown (relabel a default button, a button in the row, a bespoke dropdown), that *placement* is a separate paid add-on — use the **`avo-custom-controls`** skill for it. Build the action here; wire the button there.

## Workflow

### 1. Generate the action

```bash
bin/rails generate avo:action toggle_inactive
```

Creates `app/avo/actions/toggle_inactive.rb` with a commented skeleton for `visible`, `fields`, and `handle`. Flags:

```bash
# Standalone action (runs without selected records)
bin/rails generate avo:action generate_monthly_report --standalone

# Namespaced -> app/avo/actions/admin/approve_user.rb, class Avo::Actions::Admin::ApproveUser
bin/rails generate avo:action admin/approve_user
```

If you're writing the file by hand, mirror that path/class convention exactly.

### 2. Write `handle`

`handle` holds the business logic. It receives keyword arguments — take what you need and swallow the rest with `**args`:

```ruby
# app/avo/actions/toggle_inactive.rb
class Avo::Actions::ToggleInactive < Avo::BaseAction
  self.name = "Toggle Inactive"

  def handle(query:, fields:, current_user:, resource:, **args)
    query.each do |record|
      record.update!(inactive: !record.inactive)
    end

    succeed "Toggled status for #{query.count} records"
  end
end
```

The keyword arguments:

- `query` — the selected record(s). **An array**, in the order the records were selected, even for a single record (`records` is an alias). **Select all** across pages passes a relation instead, so iterate with `query.each`/`query.map` and don't rely on array-only or relation-only methods.
- `fields` — values submitted through the action's form fields (see below).
- `current_user` — the authenticated user.
- `resource` — the Avo resource instance that triggered the action.
- `request` — the current `ActionDispatch::Request` (add `request:` to the signature to use it).
- `index_query` — not a keyword argument; read it as a method. The Index query with filters, scopes, search and sort applied, before pagination, whatever was selected. Use it for standalone "export everything I filtered" actions. It is `nil` on Show/Edit, when the filters match nothing, on array resources that paginate at the source, and when the query can't be serialized, so write `index_query&.count`. Also available in `fields` and the modal text blocks (`nil` while `name` renders in the dropdown).

### 3. Register it on the resource

```ruby
# app/avo/resources/user.rb
class Avo::Resources::User < Avo::BaseResource
  def actions
    action Avo::Actions::ToggleInactive
    action Avo::Actions::SendWelcomeEmail, icon: "heroicons/outline/envelope"

    divider label: "Danger zone"
    action Avo::Actions::BanUser
  end
end
```

Registration options passed alongside the class:

- `icon:` — icon shown next to the action in the dropdown (Heroicons or Tabler path; default `"tabler/outline/player-play"`).
- `arguments:` — a Hash (or a proc returning one) of custom data available as `arguments` everywhere in the action class (`handle`, `fields`, and the modal blocks). Encrypted + Base64-encoded in URLs, so it's safe for sensitive values.
- `divider label: "..."` — a visual separator to group related actions.

With no further config the action shows on **Index** and **Show** (hidden on **New**), asks "Are you sure?" in a confirmation modal, runs `handle`, flashes a green success notification, and reloads the page.

## Action patterns

### Bulk (the default)
Iterate `query` — the checked rows on **Index**. Nothing special to set; this is the out-of-the-box behavior.

```ruby
def handle(query:, **args)
  query.each { |order| order.approve! }
  succeed "Approved #{query.count} orders"
end
```

### Single-record
Same `handle` — on **Show** (or via row controls) `query` is just that one record, still wrapped in an array. Use `visible` to pin it to a view when appropriate:

```ruby
self.visible = -> { view.show? }

def handle(query:, **args)
  post = query.first
  post.publish!
  succeed "Published #{post.title}"
end
```

### Standalone (no records needed)
For global reports, maintenance tasks, background jobs. Set the attribute (or generate with `--standalone`); it stays enabled with nothing selected and `handle` gets an empty `query`:

```ruby
class Avo::Actions::GenerateMonthlyReport < Avo::BaseAction
  self.standalone = true

  def handle(**args)
    ReportJob.perform_later(current_user)
    inform "Report queued — you'll get an email when it's ready."
  end
end
```

### Collect input with fields
Define `fields` to render form inputs in the modal; the submitted values arrive as `fields`. Same field DSL as resources — *most* field types, anyway. On a single record the fields are hydrated from it; otherwise the fields that don't depend on a record render as plain inputs. Association fields are the exception (see below).

```ruby
def fields
  field :notify_user, as: :boolean
  field :message, as: :textarea
end

def handle(query:, fields:, **args)
  query.each do |user|
    user.deactivate!
    user.notify(fields[:message]) if fields[:notify_user]
  end
  succeed "Done"
end
```

**Picking an associated record.** A `belongs_to` field renders in the action modal wherever the action starts: **Show**, one or several rows on **Index**, or a standalone action with no record. On a single record it opens with that record's association preselected. Before `avo` 4.2.9 it rendered only with exactly one record, so older apps guard it with `visible: -> { resource.record.present? }` (drop the guard on 4.2.9+). For a value that isn't an association, use a plain input:

```ruby
# Short list — a select with the options loaded when the form renders.
def fields
  field :user_id,
    as: :select,
    options: -> { User.order(:name).pluck(:name, :id) },
    include_blank: true
end

# Long list that needs search — a tags field in select mode.
def fields
  field :user_id,
    as: :tags,
    mode: :select,
    enforce_suggestions: true,
    fetch_values_from: "/avo/resources/users/action_options"
end
```

`fetch_values_from` points at an endpoint **you** add (a method on an `Avo::ResourcesController` subclass plus a route); it receives the typed text as `params[:q]` and returns objects with `value` and `label` keys. Either way the chosen ID arrives as `fields[:user_id]`.

### Confirmation modal
The modal is on by default. Customize its text (each may be a string or a block with access to `resource`, `record`, `view`, `arguments`, `query`, `index_query`), or turn it off for safe actions:

```ruby
self.name = "Release fish"
self.description = "Release the fish back into the ocean"
self.message = -> { record ? "Release #{record.name}?" : "Release the fish?" }
self.confirm_button_label = "Release"
self.cancel_button_label = "Keep"

self.confirmation = false               # skip the modal, run immediately on click
self.close_modal_on_backdrop_click = false  # don't lose a filled-in form on a stray click
self.modal_width = :"4xl"                  # :sm :md :lg :xl (default) :"2xl" :"3xl" :"4xl" :"5xl" :full
self.hide_confirm_button = true            # drop the Run button; Mod+Enter stops submitting too
self.hide_cancel_button = -> { view.index? } # drop the Cancel button; Escape and the header X still close
```

`hide_confirm_button` and `hide_cancel_button` take a boolean or a block with access to `resource`, `record`, `view`, `arguments`, `query`, `index_query`. Hiding Run also disables Mod+Enter, but a form with a single text-like field still submits on Enter (the browser's implicit submission). Hiding Cancel removes only the button: Escape still closes the modal unless `close_modal_on_backdrop_click` is `false`, and the header X always closes it. When both are hidden the modal renders without a footer. Hiding Cancel with `close_modal_on_backdrop_click = false` leaves keyboard users only Run, since the X needs a mouse.

### Give feedback
Queue one or more notifications from inside `handle` — call several to stack them. With no explicit feedback Avo shows a generic "Action ran successfully" info alert.

```ruby
succeed "Green — success"                      # green
inform "Blue — info"                            # blue
warn "Orange — heads up", timeout: :forever     # orange; stays until dismissed
error "Red — failure", timeout: 8000            # red; timeout in ms
silent                                           # suppress the default notification (e.g. before a redirect)
```

### Control what happens after
`handle` also picks the UI response. Default is a full-page `reload`; the last response method called wins, except `download`, which composes with the others:

| Method | Effect |
| --- | --- |
| `reload` | Full-page reload (default). |
| `redirect_to path` | Redirect elsewhere (accepts `allow_other_host:`, `status:`). |
| `download data, "file.csv"` | Trigger a file download. On its own it leaves the page as-is; add `reload` (or `redirect_to`) after it to download *and* refresh. **Pair with `self.turbo = false`** for a real file response. |
| `keep_modal_open` | Keep the modal + user input (show an error and let them retry). |
| `close_modal` / `do_nothing` | Close the modal, leave the page as-is. |
| `reload_records(query)` | Refresh only the affected rows/cards. Called bare (`reload_records`), it defaults to the records the action ran on. **Index only — not associations.** |
| `navigate_to_action Other, arguments: {...}` | Chain into another action (see below). |
| `append_to_response -> { [turbo_stream...] }` | Add your own turbo-stream responses. |

### Multi-step flows (wizards)
`navigate_to_action` passes `arguments` to a second action's modal — step 1 collects choices, step 2 renders only the relevant fields and performs the work. The second action is usually `self.visible = -> { false }` so it's reachable only through the flow. See the guide's "Build a multi-step flow" for a full two-file example.

### Trigger an action from a link
To open an action's modal from a field, dashboard card, or partial, call the class's `link_arguments` with a resource instance; it returns `[path, data]` for `link_to`:

```ruby
path, data = Avo::Actions::City::Update.link_arguments(
  resource: resource,
  arguments: { cities: [resource.record.id], render_name: true }
)
link_to resource.record.name, path, data: data
```

### Run on all matching records (select all)
When an index spans multiple pages, checking "Select all" offers to select **every matching record across all pages**, not just the visible ones. Avo serializes the (encrypted) query and rebuilds it in the action, so `handle`'s `query` covers the whole filtered set. This works out of the box — no code — but see the gotcha below if it silently disables itself.

**Coming back to the index (4.3.1+):** going Back (browser Back or the record page's **Go back** link) re-checks the rows that were selected and restores scroll. The selection is kept per browser tab and per URL (filters, sort, page), is forgotten after running an action or on reload, and a "Select all matching" choice is not kept. With `config.persistence = { driver: :session }` (4.3.11+) the selection is kept per page rather than per URL and comes back however you reach the index; turn it off with `selection: false`. System specs that expect nothing selected after **Go back** will now find rows checked.

## Gotchas

- **`query` is an array** (a relation only on Select all across pages). Even a single-record action gets `[record]`; relation methods like `update_all`, `where` or `find_each` aren't available on it, so iterate, or use `Model.where(id: query.map(&:id))`. Use `query.first` for the one-record case; don't call record methods on `query` directly. `records` is an alias.
- **Records deleted after selection are omitted.** Another user may delete a checked record before the action request arrives. Avo drops that missing record and still passes every surviving selection to `handle`; action authors do not need to rescue `ActiveRecord::RecordNotFound` for this race. `query` can therefore come back **empty** when every selected record is gone — guard with `return error "No record selected" if query.blank?` if that matters.
- **An error raised in `handle` is never silent (4.5.25+).** Where Rails shows full error pages (development and test by default) it is raised. `ActiveRecord::RecordInvalid`, `ActiveRecord::RecordNotFound` and any other error Rails answers with a 4xx come out as `Avo::ActionError`, named in its message, because Turbo reloads the page on a 4xx instead of showing the error page. Everywhere else the user gets a generic "Something went wrong" notification, and Avo logs the error and calls `Rails.error.report`. For a message the user can act on, rescue the error in `handle` and call `error`.
- **"My action doesn't show up", or is refused, is usually the policy.** With Pundit, `act_on?` in the resource's policy gates the Actions dropdown and every run: Avo asks it of the record in the URL and of each selected record (of the model class when there are none, and for a "Select all" run), and one refusal refuses the whole run. An action started from an association panel shows under the parent's `act_on_<assoc>?`, and from `avo` 4.4.4 its run asks the parent's `view_<assoc>?` and `act_on_<assoc>?` again; it still runs only on children whose own `act_on?` allows it. `authorize` on the action gates it further. Check the policy first. See the **`avo-authorization`** skill.
- **`view` is the view the action was started from.** In `authorize`, `visible`, the modal text blocks, `fields`, and `handle`, `view` (and `resource.view`) is `index`, `show`, or `edit` — the page the user opened the action from — both while the modal renders and while the action runs. It is never `new`; the modal is not a view. It arrives with the request and is checked against the route (`show` and `edit` need a record in the URL), so use it to adapt behavior (`reload_records if view.index?`), never as the only gate on who may run the action: gate people on `current_user`, and single-versus-bulk on `query.size` or `record`.
- **Every field in `fields` renders in the modal.** `hide_on`/`show_on` marks are for resource views and are ignored here. A field with a form component (text, select, hidden...) renders as an input; a display-only field (badge, key/value) renders read-only, as on Show. The one mark that counts: a badge declared with `show_on: :forms` renders as a select. The modal focuses its first input; a field with `autofocus: true` takes the focus instead (avo-fields lists the fields that support it). Use it to show context next to the inputs.
- **Required fields hold back Run (4.5.1+).** A field with `required: true`, or a `required` block that returns true, needs a value before the modal submits. Run, Mod+Enter and Enter leave the modal open, show "<Field> can't be blank" under each empty field and focus the first one; a required checkbox has to be checked, and from 4.5.6 a rich text editor holding only whitespace, or a key_value field with no row that has a key, counts as empty. Only an explicit `required:` counts: the asterisk Avo infers from a presence validation on the record doesn't block Run, because the action never saves the record. Disabled and readonly fields are skipped, and an action with `self.confirmation = false` runs without the check because nobody sees the form. The check runs in the browser only, so still guard in `handle` when a missing value would do harm.
- **The dropdown shows `name` as text (4.5.2+).** Before that it printed the string as HTML, so a block like `-> { "Release #{record.name}" }` ran markup stored in the record. Markup needs a safe string: `safe_join(["Release ", tag.strong(record.name)])`, or `.html_safe` on markup you wrote yourself. Never call `.html_safe` on interpolated record text.
- **The modal is a NEW request.** Params from the Index/Show page that opened it are **not** available in `fields`/`handle`. To prefill from the triggering page, parse `request.referer`:
  ```ruby
  field :source, as: :hidden, default: -> {
    URI.parse(request.referer).query.to_s.include?("hey=ya") ? :yes : :no
  }
  ```
- **A `belongs_to` field arrives in `handle` under its foreign key.** `field :user, as: :belongs_to` is `fields[:user_id]`; a polymorphic one arrives as `fields[:reviewable_type]` and `fields[:reviewable_id]` (4.2.7+). Both are the submitted strings, and an action does not check the type against the field's `types`, so validate it before constantizing. On `avo` older than 4.2.9 the field doesn't render in a bulk or standalone action: use `as: :select` or `as: :tags, mode: :select, fetch_values_from: "..."` and assign the ID yourself.
- **Actions also run from association panels (4.3.3+).** A `has_many` or `has_and_belongs_to_many` panel offers the actions declared on the *associated* resource, on the rows checked in the panel. `record` is `nil` while the dropdown renders (as on Index), so `name` and `arguments` blocks must handle that. From `avo` 4.4.4 the action reads the panel's parent as `parent_record` and `parent_resource` in `fields`, `handle` and every block, and keeps it through `navigate_to_action`; use it instead of passing the parent id in `arguments`. Both are `nil` outside a panel, so guard in an action that also runs on Index. Before 4.4.4 only `visible` got it, as `parent_resource.record`.
- **`reload_records` is Index-only.** It doesn't work on association tables — use `reload` there.
- **Notification bodies truncate at ~320 characters.** Keep `succeed`/`error` messages short; put long output in a `download` or a redirect.
- **File downloads need `self.turbo = false`.** Otherwise Turbo intercepts the response and the download won't fire.
- **`download` alone doesn't refresh the page.** If the action also creates or changes records, call `reload` after it — the two compose.
- **Standalone actions need `self.standalone = true`** — otherwise they're disabled when nothing is selected.
- **Select-all silently disabled?** Query serialization failed. A common cause: a model `normalizes` proc, which raises `TypeError: no _dump_data is defined for class Proc` when a filter hits the normalized attribute. Fix in `config/application.rb`:
  ```ruby
  config.active_record.marshalling_format_version = 7.1
  ```
- **Buttons/controls are a different skill.** "Add a button that runs this action" outside the Actions dropdown is the paid **`avo-custom-controls`** add-on. Build the action here; don't hand-roll control markup.

## Report

When done, tell the user:

- The action file created/edited (`app/avo/actions/<name>.rb`) and the resource(s) it was registered on.
- Which pattern it uses (bulk / single-record / standalone / with-fields / multi-step) and any key attributes set (`standalone`, `visible`, `authorize`, `confirmation`, `turbo`).
- What `handle` does, the feedback it gives, and the response after it runs (reload / redirect / download / reload_records / navigate_to_action).
- Any follow-ups the user still needs to do themselves: a Pundit `act_on?` entry, the `marshalling_format_version` config for select-all, or wiring a custom button via `avo-custom-controls`.
