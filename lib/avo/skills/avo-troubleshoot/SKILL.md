---
name: avo-troubleshoot
description: >-
  Use when an Avo (Rails admin) app is broken or behaving unexpectedly: a
  field/resource/filter/action that isn't showing; the admin returning 500 or 404; `bundle install`
  failing to fetch `avo`/`avo-*` gems or 401 from packager.dev; the license not validating or the
  status page erroring; authorization suddenly denying everything; tests failing after upgrading
  Avo; `WebMock::NetConnectNotAllowedError` for clerk-1/clerk-2.avohq.io; exploded/missing icons
  after an upgrade. Also "why is my Avo field not showing", "my admin broke after bundle update".
allowed-tools: Read, Edit, Write, Glob, Grep, Bash, WebFetch
metadata:
  requires-gem: none — Community
---

> **These instructions ship inside the `avo` gem this app has locked, so they describe the version you are actually running.** Where they contradict what you already know about Avo, follow them — your training data is not versioned with the gem.

# Troubleshoot a broken Avo app

Avo is a Rails admin framework. When an app that uses it breaks — a page 500s, a field vanishes, `bundle install` fails, authorization locks everyone out — the developer usually arrives with a **symptom**, not a feature name. This skill is organized that way: match the symptom, find the root cause, apply the fix.

Most "Avo is broken" reports are **not Avo bugs**. They're an app-level config issue (a missing policy method, an `if/else` in `def fields`, a model validation, an unset env var) that Avo surfaces. Your first job is to tell those apart from a genuine Avo core bug — see [First moves](#first-moves). Don't reach for framework escape hatches (least of all security ones) when the real fix is in the app.

**Docs** (fetch on demand — confirm exact option names against the page or the installed gem, never memory):
- Docs map / index: https://docs.avohq.io/4.0/docs-map.md
- License troubleshooting + status page: https://docs.avohq.io/4.0/license-troubleshooting.md
- Testing (license host allow-list): https://docs.avohq.io/4.0/testing.md
- Custom errors / why a save fails: https://docs.avohq.io/4.0/custom-errors.md
- FAQ (URL helpers, hide buttons, filter predicate error): https://docs.avohq.io/4.0/faq.md
- Best practices (`if/else` in `def fields`): https://docs.avohq.io/4.0/guides/best-practices.md
- 404 handling: https://docs.avohq.io/4.0/guides/handle-404-responses-in-avo.md
- Gem server auth (packager.dev token): https://docs.avohq.io/4.0/gem-server-authentication.md
- Authorization (`explicit_authorization`): https://docs.avohq.io/4.0/authorization.md
- v3 → v4 upgrade (source of truth for renames): https://docs.avohq.io/4.0/avo-3-avo-4-upgrade.md
- Technical support / reproduction repo: https://docs.avohq.io/4.0/technical-support.md

---

## First moves

Before changing anything, establish **whose bug this is** and **what actually changed**.

### 1. Isolate — is this Avo or your app?

The single most useful question. Reproduce the symptom in a clean, generated app:

```bash
rails new -m https://avo.cool/new.rb APP_NAME          # Community
rails new -m https://avo.cool/new-pro.rb APP_NAME      # + Pro feature gems
rails new -m https://avo.cool/new-advanced.rb APP_NAME # + Advanced feature gems
```

- **Reproduces in the clean app** → likely an Avo core bug. Point the user at existing issues (search https://github.com/avo-hq/avo/issues) and, if new, https://avo.cool/new-issue — a fresh repro app is exactly what the team needs.
- **Does not reproduce** → it's your app's config/data/other gems. Fix it here; don't file it as an Avo bug.

### 2. Scope discipline

Avo's OSS support covers Avo and the `avo-*` libraries — **not** app-specific issues (config unrelated to Avo, conflicts with other gems, deployment/infra, your data, integrations). Keep the line clear when you report back: "this is your app's `X`, fixed here" vs. "this is Avo core, here's the issue to follow." Don't send someone to GitHub for something that lives in their `def fields`.

### 3. Verify against the installed source, not memory

Option names changed between v3 and v4 (see the [upgrade section](#v3--v4-upgrade)). Before recommending a renamed/removed option, confirm it exists in the **version actually installed**:

```bash
bundle show avo          # prints the gem's path — grep it for the option
bundle show avo-dashboards   # each add-on lives in its own gem in v4
grep -rn "explicit_authorization" "$(bundle show avo)/lib"
```

### 4. Two reflexes that resolve a surprising number of reports

- **Restart the server** after editing `config/initializers/avo.rb`, adding a Pundit policy, or setting `current_user_method`. Initializer and auth wiring changes don't hot-reload.
- **Never silently flip a security default to "fix" a symptom.** Setting `config.explicit_authorization = false` makes controls with a missing policy class or association rule reappear, because it re-opens the insecure v3 default for those. It does not bring back a missing resource method (`index?`, `show?`, `search?`, `reorder?`, `destroy?`...) or file rule: a Pundit policy without one refuses either way. The fix is the missing policy method, not disabling the check. Only revert the default deliberately, with the user's informed sign-off.

---

## Symptom → diagnosis

| Symptom | Most likely cause | Jump |
| --- | --- | --- |
| A field / resource / action / filter isn't showing | `if/else` in `def fields`, or a missing policy under v4's stricter default, or auth not wired, or no server restart | [↓](#a-field--resource--action--filter-isnt-showing) |
| Authorization suddenly denies everything (after upgrade) | `explicit_authorization` default flipped `false → true` in v4 | [↓](#authorization-suddenly-denies-everything) |
| 500 on save / create / update / destroy | A **model** validation or exception surfaced by Avo — usually not an Avo bug | [↓](#500-on-save--create--update--destroy) |
| 404 in the admin | `ActiveRecord::RecordNotFound`; Avo defers to Rails' 404 unless you rescue it | [↓](#404-in-the-admin) |
| `No valid predicate for combinator` when filtering | Ransack's `ignore_unknown_conditions` is `false` | [↓](#no-valid-predicate-for-combinator-when-filtering) |
| `undefined method 'xxx_path'` inside an Avo block | Avo is a Rails engine — needs `main_app.` prefix | [↓](#url-helpers-blow-up-inside-avo-blocks) |
| Index search box does nothing — the unfiltered rows stay | `self.search[:query]` returns an Array; the index needs a relation | [↓](#the-index-search-box-silently-does-nothing) |
| License won't validate / status page errors | Key not set on the server; check the status page | [↓](#license-wont-validate) |
| Every admin page shows "Temporarily unavailable" | The license could not be validated for longer than the grace period, or never | [↓](#license-wont-validate) |
| Tests fail after adding/upgrading Avo (`WebMock::NetConnectNotAllowedError`) | v4's outbound license check to `clerk-*.avohq.io` is blocked | [↓](#tests-fail-after-adding-or-upgrading-avo) |
| `bundle install` can't fetch `avo-*` / 401 / 403 | packager.dev token not seen by Bundler, or a blocked host in sandboxes | [↓](#bundle-install-cant-fetch-avo--gems) |
| `unknown keyword: quirks_mode` after adding Avo (often in `assets:precompile`) | Adding Avo pulled json 3.x into the lock; ActiveSupport below 8.1 can't use it | [↓](#unknown-keyword-quirks_mode-after-adding-avo) |
| Exploded / missing icons, or other odd behavior after a version bump | Silent v4 behavior changes and renames | [↓](#v3--v4-upgrade) |

### A field / resource / action / filter isn't showing

Work through these in order — the first two are by far the most common.

1. **`if/else` inside `def fields`.** Avo needs the *complete* field list on every request to wire up filters, permitted params, and the UI. A conditional that adds `field :a` in one branch and `field :b` in another means Avo only ever sees one of them — so filters go missing, params aren't permitted, and fields disappear. **Fix:** declare every field unconditionally and gate it with `visible:`.

   ```ruby
   # Wrong — the list is [special] or [regular], never both
   def fields
     if params[:special_case].present?
       field :special_field, as: :text
     else
       field :regular_field, as: :text
     end
   end

   # Right — both are always declared; visibility is computed
   def fields
     field :special_field, as: :text, visible: -> { params[:special_case].present? }
     field :regular_field, as: :text, visible: -> { params[:special_case].blank? }
   end
   ```

   → `guides/best-practices.html`

2. **A missing policy under v4's stricter default.** In Avo 4, `config.explicit_authorization` defaults to `true`: a resource without a policy **class**, or a control whose **association rule** (`view_comments?`, `attach_comments?`...) is missing, is **denied silently**: no error, it just doesn't render. A missing **resource method** (`search?`, `reorder?`, `destroy?`...) or file rule is denied with a Pundit policy whatever the setting says (Action Policy answers it with `default_rule`). **Fix:** add the policy method for what's hidden, don't disable the check. Button/field visibility maps to policy methods:

   - Show → `show?`, Edit → `edit?`, Delete → `destroy?`, Index → `index?`
   - Upload/Download/Delete attachment → `upload_{FIELD}?` / `download_{FIELD}?` / `delete_{FIELD}?`. A Pundit policy without `upload_{FIELD}?` refuses even with `explicit_authorization` off, and the refusal also drops a file sent with a create, an update, an action or the REST API (avo 4.5.15+) — a file that "doesn't save" is often this.
   - Create/Attach/Detach in an association panel → `create_{association}?` / `attach_{association}?` / `detach_{association}?` (e.g. `attach_posts?`), on the parent's policy. A `has_one` panel's Create and Attach that vanished after upgrading to avo 4.5.27+ are this: before, they showed without the method.
   - One field missing for some users or on one interface → the policy withholds it with `whitelisted_fields` / `blacklisted_fields`, or with a prefixed list such as `api_blacklisted_fields` or `agent_blacklisted_fields` (AI chat and MCP) (avo-authorization 4.5.4+)
   - A whole resource missing on one interface, along with the association fields that point at it → an access method such as `api_access?` or `agent_access?` answers `false` on its policy (avo-authorization 4.5.4+)
   - A file missing from the Media Library → the record it's attached to is outside the user's policy scope, or refuses `show?` or `download_{FIELD}?`

   A policy method that **raises** is not a denial (avo-authorization 4.5.3+). In development and test the error raises, so the page or spec fails on it. In production the control stays hidden, and Avo reports the error to `Rails.error` and logs the error class, policy and method. A control hidden only in production, or a suite that fails right after upgrading avo-authorization, is usually a policy method that reads `record` while Avo asks it about the model class (`act_on?` and `search?` on Index): guard it with `record.is_a?(Post)`. With Action Policy, check `manage?` first, since it answers every rule the policy doesn't define.

   → `authorization.html`, `faq.html`

3. **Authorization not wired.** Symptoms also appear when the plumbing is incomplete: the Authorization add-on isn't installed, `config.authorization_client` is still `nil` (the generated initializer sets it to `nil`, which turns policies off and lets every signed-in user through — set it to `:pundit`, `:action_policy` for Action Policy policies, or `:cancancan` for a CanCanCan `Ability` (the last two need avo-authorization `4.4.1`+; each raises `Avo::MissingGemError` when its gem isn't in the bundle)), `current_user_method` isn't set, the Pundit policy doesn't exist, or the server wasn't restarted after any of those. Also check the license: if the initializer sets a client but the license lacks the `avo-authorization` add-on (lapsed, downgraded, or a dev/test/CI environment running without the license key), Avo refuses every resource — empty lists, `404` on show/edit, and a banner explaining why — rather than skipping policies. → `faq.html` ("The authorization features are not working")

4. **Server not restarted** after editing the initializer or adding a policy. Restart and re-check before digging deeper.

### Authorization suddenly denies everything

Almost always a v3 to v4 upgrade side effect: `config.explicit_authorization` flipped from `false` to `true`. Under v3, a missing policy class or association rule fell back to **authorized**; under v4 it falls back to **denied**. Incomplete policies that "worked" on v3 now hide records, fields, and actions.

**Fix:** audit your policies and add the methods that are now required (see the mapping above). The escape hatch `config.explicit_authorization = false` restores the old behavior for missing classes and association rules only (a Pundit policy missing `search?` or `destroy?` still refuses, so search stays empty until you add the method), and it re-opens the insecure default across the whole app: treat it as a deliberate, user-approved choice, not a quick unblock. See `authorization.html` and the upgrade section below.

### 500 on save / create / update / destroy

Usually **not** an Avo bug — it's your model refusing the write, surfaced by Avo:

- Any `errors.add(...)` from a `validate` method or `validates` rule **aborts** the create/update. Attribute errors render inline under the field; `:base` errors (and errors for attributes with no field on the form) render as an alert banner.
- Exceptions raised *outside* validation during save/destroy (a foreign-key constraint on delete, a failing `after_save`) are **caught** and shown as a `:base` alert — so this fails gracefully rather than 500-ing.
- Developers additionally see the full backtrace in the alert; this is gated on `Avo::Current.user_is_developer?`, so end users only see the message.

**So:** check the model's validations and callbacks first. If you're seeing an actual unhandled 500 (not the alert), reproduce in a clean app before suspecting Avo. → `custom-errors.html`

### 404 in the admin

When Rails raises `ActiveRecord::RecordNotFound`, Avo lets Rails render its default 404 page. To handle it yourself (e.g. redirect to the admin root), eject the application controller and rescue the exception:

```bash
rails generate avo:eject --controller application_controller
```

```ruby
class Avo::ApplicationController
  rescue_from ActiveRecord::RecordNotFound, with: -> {
    redirect_to Avo.configuration.root_path, notice: t("avo.no_item_found")
  }
end
```

→ `guides/handle-404-responses-in-avo.html`

### `No valid predicate for combinator` when filtering

Ransack raises this when its `ignore_unknown_conditions` option is `false`. It is a Ransack setting, not an Avo one. Set it back to `true` (Ransack's default):

```ruby
# config/initializers/ransack.rb
Ransack.configure do |config|
  config.ignore_unknown_conditions = true
end
```

→ `faq.html`

### URL helpers blow up inside Avo blocks

`undefined method 'partner_home_url'` (or similar) inside a field block, computed field, or any Avo DSL. Avo runs that code inside its own Rails **engine**, so your main app's route helpers aren't in scope. Prefix them with `main_app.`:

```ruby
field :partner_home, as: :text, as_html: true do
  link_to "Partner", main_app.partner_home_url(record) # not partner_home_url(record)
end
```

Prefer Rails route helpers (with `main_app.` / `avo.`) over hardcoded paths everywhere. → `faq.html`

### The index search box silently does nothing

Typing in a resource's index search box leaves the previous, unfiltered rows on screen with no visible error. The request actually failed with `NoMethodError: undefined method 'order' for an instance of Array` — the resource's `self.search[:query]` returns the Array shape used by [custom search providers](https://docs.avohq.io/4.0/search-api.md#custom-search-providers), and the index builds a table from database records, so it needs an `ActiveRecord::Relation` to sort, filter, scope and paginate.

Only **global search**, **searchable associations** and the `belongs_to` dynamic filter take an Array. Branch on `search_type` and keep the relation as the fallback, so any surface that doesn't inject the local still gets a usable query:

```ruby
self.search = {
  query: -> do
    case (search_type if defined?(search_type))
    when :global, :association
      [{_id: 1, _label: "Record One", _url: "https://example.com/1"}]
    else # the resource index and the kanban card picker — these require a relation
      query.ransack(id_eq: params[:q], m: "or").result(distinct: false)
    end
  end
}
```

→ `search-api.html#custom-search-providers`

### License won't validate

1. **Key not set on the server.** The most frequent cause. Confirm `config.license_key = ENV["AVO_LICENSE_KEY"]` and that the env var is actually present in **production** (not just locally).
2. **Check the status page.** Every Avo app exposes `https://yourapp.com/<mount>/status` — e.g. `/admin/status` if you mounted Avo at `admin`. It shows whether the license authenticated and the raw response from the check server. The viewing user must be an Avo admin.
3. **Key hidden on the status page.** The key is redacted by default; set `exclude_from_status = []` in the initializer if you need to see it while debugging.
4. **The key was rotated.** A license key replaced from https://avohq.io/licenses stops working at once; apps keep running on their last check for a while, then report the license invalid until the new `config.license_key` is deployed to every environment.
5. **Every admin page says "Temporarily unavailable"** (with "Access has been paused. The team that maintains this app can restore it for you."). Avo could not validate the license for longer than the grace period, or never could: first boot with the server unreachable, a deploy that lost the cached answer, or an invalid key. Non-HTML requests get a 503. Admins and developers see a link to the status page, and when neither license server answered, a line saying Avo could not reach it (`avo-licensing` 4.5.0+), so a network problem does not read as a bad key. The status page says why and that the app retries every minute. In development and test the page prints the reason and four hints. Fix it in this order:
   - Open the status page and read the reason.
   - Check `config.license_key` and that the key is set in this environment.
   - Check the server can reach `clerk-1.avohq.io` and `clerk-2.avohq.io`. From `avo-licensing` 4.5.0 an unreachable server is logged on every admin request (`log/avo.log` unless `config.logger` points elsewhere) as "Avo could not reach the license server ... The license key was not rejected", and the status page names the network error (`Connection error.` = DNS, `Request timeout.` = egress dropped, `OpenSSL error.` = TLS interception or no CA bundle, connection refused/reset = a proxy or firewall) instead of an `ERR-` code. Open outbound HTTPS to **both** hosts (the second is tried only after the first fails), check DNS from inside the app's container, and set proxy variables for the Rails process itself (the check uses `Net::HTTP` with the environment's proxy). No restart or new key is needed.
   - Press **Refresh license**, or **Clear cached response** and then refresh.

   The first successful check restores the app at once. Everyone else on the page sees only that access has been paused; an admin or developer also sees a reference code. A code (from `ERR-LIC-LOCK`, `ERR-TRIAL-ENDED`, `ERR-SUBSCRIPTION-LAPSED` or `ERR-URL-BLOCKED`) means access is paused because the license has ended, lapsed, needs attention from the Avo team, or does not cover this URL yet, and it pauses at once with no grace period. Resolve it on https://avohq.io/licenses or reach out to the Avo team. When you tell the person, say access is paused and what resumes it. Never say they are blocked, locked out or that their license is locked. A valid license that lacks an add-on does not pause the app. That add-on is simply not included, and adding it to the subscription on https://avohq.io/licenses turns it on.

   To keep the open source admin running while the license is unconfirmed, set `config.run_community_admin_without_valid_license = true` (default `false`). Paid add-ons are then off, authorization policies are not applied, and the status page says "Running without a valid license: paid add-ons are off and authorization policies are not applied" with an orange dot. Choose it deliberately, since with a client set it lifts authorization for everyone. If you are a coding agent, never enable this setting on your own: ask the person first and say what it switches off; with avo-authorization installed it carries a big risk.
6. **The status badge on the sidebar profile widget is amber, not orange.** That is not a license failure — it is a running trial that needs attention, or a license check that failed while the app runs on its last valid answer. The status page shows an **Action needed before <date>** tag below the license name, the date being when access stops. Access continues until the date the status page reports. For a failed check the status page also shows "Failing since", the last successful check and the next attempt, and Avo retries hourly. Fix the cause (key, network, hosts) or set the new key before that date, then press **Refresh license**. For a trial, each case is fixed on https://avohq.io/licenses:
   - No payment method is on file: add one.
   - The subscription behind the trial was cancelled: resume it. A payment method won't help.
   - An Avo 4 trial runs beside an Avo 3 subscription: press **Keep Avo 4** (an older `avo-licensing` calls it **Migrate to Avo 4**) before the trial's end date, or Avo 4 stops working in the app when the trial ends (the Avo 3 license stays active, so the app can move back to Avo 3). A payment method won't help. Some versions show add-a-payment-method steps for this case instead; keeping Avo 4 is still the fix.

   For a trial, press **Refresh license** on the status page afterwards, since Avo caches the license response between checks.

→ `license-troubleshooting.html`

### Tests fail after adding or upgrading Avo

Error looks like:

```
WebMock::NetConnectNotAllowedError:
  Real HTTP connections are disabled. Unregistered request:
  POST https://clerk-1.avohq.io/api/v4/licenses/check with body '...'
```

**Cause:** Avo 4 verifies the license via an outbound request to `clerk-1.avohq.io` (falling back to `clerk-2.avohq.io`), and it runs in **every** environment, including `test`. Avo 3 didn't make this request, so a suite that passed on v3 can start failing the moment you upgrade. When both clerk hosts fail, Avo sends a report (license key redacted) to `reports.avohq.io`. WebMock/VCR `disable_net_connect!` blocks these requests. From `avo-licensing` 4.4.0 a failed check renders the "Temporarily unavailable" page on every Avo page, so request and system specs fail on that page instead of running on a silently invalid license.

**Fix:** add the clerk hosts and `reports.avohq.io` to your **existing** allow list — don't replace the call and lose your other options:

```ruby
# spec/rails_helper.rb, spec/spec_helper.rb, or test/test_helper.rb
WebMock.disable_net_connect!(
  allow_localhost: true,
  allow: ["clerk-1.avohq.io", "clerk-2.avohq.io", "reports.avohq.io"] # add to whatever is already here
)
```

VCR equivalent:

```ruby
VCR.configure do |config|
  config.ignore_hosts "clerk-1.avohq.io", "clerk-2.avohq.io", "reports.avohq.io"
end
```

Only needed if you explicitly disable outbound connections in tests. → `testing.html`, `license-troubleshooting.html`

### `bundle install` can't fetch `avo-*` gems

Paid add-on gems are served from `packager.dev` and need a **Gem Server Token** that Bundler can see.

- **401 Unauthorized** → Bundler doesn't have the token. Set it as an environment variable Bundler reads, or in the global bundle config:

  ```bash
  export BUNDLE_PACKAGER__DEV=xxx                          # server / CI
  bundle config set --global https://packager.dev/avo-hq/ xxx  # local dev
  ```

- **`.env` does not work.** Bundler does not load `.env`, so putting the token there silently fails. Use a real environment variable (via `export`, the host's env settings, CI secrets, or a Docker/Kamal build secret).
- **403 Forbidden inside a sandbox / cloud agent** (Claude Code cloud, Cursor background agents, restricted egress). If the token *is* set correctly, a 403 usually means a **network allowlist is blocking `packager.dev`**, not bad auth. Add `packager.dev` to the environment's allowed hosts and retry.
- **Token was rotated.** A Gem Server Token replaced from https://avohq.io/licenses stops working immediately, so a previously working `bundle install` starts failing with 401/403 until `BUNDLE_PACKAGER__DEV` (or the bundle config) holds the new one on developer machines, CI and Docker builds.
- **v4 gem split.** In Avo 4 each feature ships as its own add-on gem (`avo-dashboards`, `avo-menu`, `avo-advanced_search`, `avo-authorization`, `avo-record_reordering`, `avo-dynamic_filters`, `avo-nested`, …); the legacy v3 bundle gems (`avo-pro`, `avo-advanced`) are gone. If a feature vanished after upgrading, you likely need to add its specific gem. See the upgrade section.

→ `gem-server-authentication.html`

### `unknown keyword: quirks_mode` after adding Avo

The app worked, you added Avo, and now something raises:

```
ArgumentError: unknown keyword: quirks_mode
  json-3.x/lib/json/common.rb:… in 'JSON.generate'
  activesupport-7.x/lib/active_support/json/encoding.rb:… in 'JSONGemEncoder#stringify'
```

**This is not an Avo bug, and the fix is one line.** Every ActiveSupport below **8.1.0** encodes JSON with `JSON.generate(..., quirks_mode: true)`. **json 3.0 removed that keyword**, so on Rails < 8.1 any ActiveSupport JSON encode raises the moment json 3.x is the resolved version. It commonly surfaces during `assets:precompile` (Propshaft writes its manifest with `to_json`), but it can hit any `to_json` / `render json:` path.

Avo is the trigger, not the cause. Most apps have **no `json` entry in `Gemfile.lock`** — they use the json that ships with Ruby as a default gem (2.x). Avo depends on `pagy`, and pagy declares `json >= 0`; adding Avo materializes `json` into the lock, and Bundler resolves it to the newest release.

Two fixes:

```ruby
# Gemfile — staying on Rails < 8.1: pin json to what you had before
gem "json", "< 3"
```

or upgrade to **Rails 8.1+**, where ActiveSupport no longer passes the keyword and json 3.x is fine.

Confirm which version you resolved, and what dragged it in:

```bash
bundle list | grep -E "json|activesupport"   # which versions actually resolved
grep -n -B4 '^      json' Gemfile.lock       # which gem asked for it (expect pagy)
```

---

## v3 → v4 upgrade

If the breakage started right after a version bump, it's probably one of Avo 4's **silent behavior changes** (passes tests, changes runtime) or a **rename** (option removed/renamed). The canonical, always-current source is https://docs.avohq.io/4.0/avo-3-avo-4-upgrade.md — fetch it before recommending any rename.

### Drive the upgrade with this agent prompt

For a full, methodical v3 → v4 upgrade, hand this prompt to a coding agent working **in the user's app** (it's the upgrade guide's own embedded prompt — reproduced here so you can run it directly):

```
Upgrade this Avo 3 app to Avo 4 using https://docs.avohq.io/4.0/avo-3-avo-4-upgrade.md as the source of truth. You may run shell commands (grep, bundle, the test suite, git) without asking each time — but ask before anything destructive or ambiguous.

Setup
- Confirm all incremental Avo 3 upgrades are applied up to the current version (https://docs.avohq.io/3.0/upgrade.html). If not, stop and tell me.
- Create a new branch. Run the test suite to capture a baseline; if it's already red, stop and tell me.
- Commit after each chapter, with the chapter name in the message.

Inventory before editing
- For each chapter, grep the codebase for the APIs it touches BEFORE changing anything (e.g. main_panel, no_confirmation, cluster/row, profile_photo, cover_photo, branding, with_tools, result_path, params[:via_association], `size:` in pagination, PanelComponent, the renamed view-type components, etc.).
- Many chapters won't apply. Mark each APPLIES / NOT USED / NEEDS REVIEW. Never apply a change for an API the app doesn't use.

Gems first
- Avo 4 requires Ruby >= 3.2. Check the app's Ruby version and bump it if needed before updating the gems.
- Update the Gemfile to >= 4.0.0 for `avo` and every `avo-*` gem in use (check for avo-nested, avo-rhino_field, avo-dynamic_filters, etc.), move private gems under the packager.dev source block, run bundle, and boot the app before touching app code.
- Nested forms now need the separate avo-nested gem — add it if has_many/has_one/habtm use `nested`.

Apply, per chapter
- Make the change, boot the app, re-run tests. Prefer Rails route helpers over hardcoded paths.
- When a chapter links a sub-page (appearance, global search, badge, etc.), fetch and follow it rather than guessing the new API.

⚠️ Silent behavior changes — these pass tests but change runtime behavior, flag each explicitly:
- `explicit_authorization` now defaults to true, so a missing policy class or association rule is now DENIED. `false` brings those back but not a missing resource method or file rule, which a Pundit policy refuses either way. Audit policies and define the missing methods.
- Action `no_confirmation` → `confirmation`, default flipped (modal now shows by default).
- `params[:via_association]` is gone → any `== 'has_many'` branch silently falls through to else. Migrate to `search_type`, guarded with `defined?(search_type)`: only avo-advanced_search, avo-dynamic_filters and avo-kanban inject it.
- Dynamic filters `always_expanded` now defaults to true.

Output
- Produce avo-3-to-4-upgrade.md: one checklist item per chapter with status (applied / skipped / needs-review) and what changed.
- End with "Manual verification needed" — things tests can't catch: missing/exploded icons (Heroicons→Tabler), avatar/cover rendering, custom CSS referencing old --avo-* variables or Algolia .aa-* selectors, appearance/branding visuals.

Don't invent APIs — if the guide doesn't cover a case, stop and ask.
```

### Silent behavior changes (green tests, different runtime) — check these first

These are the ones that break a "working" app without any error:

- **`explicit_authorization` now defaults to `true`**: a missing policy class or association rule now **denies**. A missing resource method (`search?`, `destroy?`...) refuses with Pundit either way. See [Authorization suddenly denies everything](#authorization-suddenly-denies-everything).
- **Action `no_confirmation` → `confirmation`, default flipped.** v3 skipped the modal by default; v4 **shows** it by default. `self.no_confirmation = true` becomes `self.confirmation = false`.
- **`params[:via_association]` removed.** The v4 searchable-association picker no longer sets it, so any `if params[:via_association] == 'has_many'` branch silently falls through to `else` (wrong scope, no error). Migrate to the `search_type` local (`:global` / `:resource` / `:association` / `:kanban`). Only avo-advanced_search, avo-dynamic_filters (its `belongs_to` filter, as `:association`) and avo-kanban inject it; core search without avo-advanced_search, avo-ai and avo-mcp_server run the proc without it, and a bare reference raises there, so guard it: `defined?(search_type) && search_type == :association`. `params[:for_kanban_board]` is likewise gone → the same guarded check against `:kanban`.
- **Field `help` / `label_help` render as text** (avo 4.5.1+). v3 rendered (sanitized) HTML; v4 shows the tags unless the value is a safe string. Append `.html_safe` to help markup you wrote yourself, or build it with `link_to`/`safe_join`; never `.html_safe` a string that interpolates record data.
- **Dynamic filters `always_expanded` now defaults to `true`** — the filter bar shows expanded and the toggle button is hidden. Set `config.dynamic_filters.always_expanded = false` inside `Avo.configure` to restore.

### Renamed / removed at a glance

| Avo 3 | Avo 4 | Notes |
| --- | --- | --- |
| `no_confirmation = true` | `confirmation = false` | default flipped (see above) |
| `main_panel do` | `card do` / `panel do` (+ `header`) | `main_panel` removed; wrapping depends on sidebar/preceding content |
| `Avo::PanelComponent` | `Avo::UI::PanelComponent` | also `with_tools` → `with_controls`; wrap field lists in `ui.description_list` |
| `field_container` helper | `ui.description_list` | removed; a plain `<div>` is not a safe swap |
| `cluster` / `row` blocks | `field ..., width: 50` | removed; adjacent fields with `width < 100` sit on one row |
| pagination `size:` | `slots:` | |
| `config.branding` | `config.appearance` | `colors:` hash gone (use `accent:` / `accent_colors:`); CSS vars renamed (`--avo-color-*` → `--color-*`) |
| Heroicons (`heroicons/...`) | Tabler (`tabler/outline/...`) | **"exploded" UI = missing icons.** See the `avo-menu-icons` skill and PR avo-hq/avo#4342 |
| `self.profile_photo` | `self.avatar` | now used across Show/Edit/breadcrumbs |
| `self.cover_photo` | `self.cover` | |
| `Avo::Index::ResourceTableComponent` / `ResourceMapComponent` | `Avo::ViewTypes::TableComponent` / `MapComponent` | update `self.components` keys |
| `config.disabled_features = [:global_search]` | `config.global_search = { enabled: false }` | |
| `config.full_width_index_view = true` | `config.container_width = { index: :full }` | |
| `avo-pro` / `avo-advanced` (legacy v3 bundles) | individual add-on gems | see the [gem split](#bundle-install-cant-fetch-avo--gems) |

"Exploded" layout, blank avatars/covers, or off colors after an upgrade are the **manual-verification** items — tests won't catch them. Check icons (Heroicons → Tabler), avatar/cover rendering, and any custom CSS referencing old `--avo-*` variables or Algolia `.aa-*` selectors (the searchable-association picker and global search were rewritten without Algolia).

---

## Report

When you finish, tell the user plainly:

1. **Symptom → root cause → fix.** What broke, why, and exactly what you changed (file + option).
2. **Whose bug it was.** App config/data (fixed here) vs. Avo core (searched issues; if new, share https://avo.cool/new-issue and note that a repro from `rails new -m https://avo.cool/new.rb` is what the team needs). Don't blur the line.
3. **Security note, if relevant.** If authorization was involved, confirm you added the missing policy method rather than disabling `explicit_authorization` — and if the user insists on the escape hatch, say plainly that it re-opens the insecure default app-wide.
4. **Manual verification needed.** Anything tests can't confirm — exploded/missing icons, avatar/cover rendering, appearance/branding visuals, custom CSS on renamed variables — as an explicit checklist.
5. **Restart reminder** if the fix touched the initializer, a policy, or auth wiring.
