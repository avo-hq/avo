# Avo - Toolkit for building internal tools with Rails and Hotwire

This codebase is yours: what it's for and how it's built are your call, and you'll keep building on it.

## Developing components

The `Avo::DiscreetInformationComponent` component was created by hand. Use that as a template for other components.

See the patterns applied in the `rb`, `erb` and `css` files.

Alwyas create lookbook previews for the components you develop.

Every lookbook preview should have a `default` view with some variations of the component.

Don't implement a component if the Figma MCP is not available and fails and alert the developer.

Never write emdashes in copy or docs.

#### CSS

- Use clean CSS and convert the variables to Tailwind CSS `@apply` statements where possible.
- add the new component to the `src/input.css` file.
- use the BEMCSS methodology for the component classes.
- when the width and height are the same, use the `size-` class instead of `width-` and `height-`.
- don't use `left`/`right` modifiers as we need to support RTL. Use `start`/`end` instead. Same for short names like `ml`, `mr`, `pl`, `pr`, `left`, `right`, etc.

#### Figma

- check the components and see if they use other components. If so, use the existing components.
- don't add the default color in `var()` statements when implementing them from Figma.
- when the Figma component has an "icon-mode", usually this doesn't need to be an option inn tha actual component but make it react properly to when the component doesn't have text or other elements.

#### SVGs

- use `svg` helper to render the SVGs.
- use the `helpers.svg` helper to render the SVGs only in view components, never in lookbook previews.
- use a string that is composed of `tabler/outline/{NAME_OF_ICON}` or `tabler/filled/{NAME_OF_ICON}` and the name of the icon and choose an existing icon from the library. if you can't think of one use `paperclip`, `info-circle`, or `external-link` for outgoing links.

#### Tailwind CSS

- when writing css try to use the `@apply` directive whenever you can and preserve the regular Tailwind syntax.
- when writing media queries, try to land in Tailwind's regular breakpoints and write the media query as a Tailwind prefix `sm:text-sm` instead of `@media (min-width: 640px) { .text-sm { font-size: 1rem; } }`.
- we work only with Tailwind CSS v4 and above. don't try to support anything below v4.

#### Naming conventions

- use header, sidebar, and body for the component areas.
- use `title` instead of `name` when you need to reference the title of a component.

#### Node.js

- use `yarn`, not npm

#### Files

## Javascript

We use StimulusJS for the javascript.
Aboid writing inline script tags in the HTML unless instructed so or mentioned some kind of "temporary" or "quick" solution .

Wherever you need to toggle the visibility of an element, use the `toggleHidden` helper function.

## HTML Structure

When toggling the visibility of some html elements, use the `hidden` HTML attribute instead of the `hidden` class.

## Ruby on Rails

Whenever possible use the `partial:` keyword when rendering partials unless needed otherwise.

### Class as a URL parameter (slug)

When a class travels in a URL (a scope, filter, action, or any selectable type), encode it as a readable slug, not the raw class name, and resolve it back by matching against the objects you already registered.

Never `constantize` the param. It is user input, and constantizing it means arbitrary class loading (autoload DoS, information disclosure, gadget surface). Match against a known set instead.

Parameterize: derive a stable slug from the class. Keep the full namespace path; do not `demodulize`, or nested classes collide (`A::Active` and `B::Active` both become `active`). `underscore` turns `::` into `/`; map that boundary to `-` so the URL builder does not `%2F` encode a slash.

```ruby
def self.param
  @param ||= name.underscore               # Avo::Scopes::Admin::NonAdmins => "avo/scopes/admin/non_admins"
              .delete_prefix("avo/scopes/") # => "admin/non_admins" (strip the type's conventional root)
              .tr("/", "-")                 # => "admin-non_admins"
end
```

Result: `/admin/resources/users?scope=admin-non_admins`

Class and module names are CamelCase, so `_` only comes from a word boundary and `-` only from a `::` boundary. `admin-non_admins` maps unambiguously to `Admin::NonAdmins`, and distinct nested classes never collide.

Deparameterize: match the computed slug against the registered set and return the class. Do not rebuild the class from the string.

```ruby
scopes.find { |scope| scope.param == params[:scope] }
```

Guards:

- Let `self.param` be overridden for a custom short slug (`scope=vip`), which also breaks the rare collision.
- Assert slug uniqueness within the set at boot; raise and point the author at `self.param` on conflict.
- During a transition, also accept the legacy value so bookmarked URLs keep working (`scope.param == p || scope.name == p`); drop the fallback a version later.

## Comments

- **Comments explain why, never what.** A comment earns its place only when it carries something the code cannot: the reason behind a non-obvious choice, the constraint or bug that forced it, the tradeoff taken, a link to the issue. If the code needs a comment to be understood, rename or simplify it first.
- **Comments wrap at 120 and aim for one or two lines** (file header excepted). Reflow anything wrapped at 80. A third or fourth line is fine when cutting it would lose a why: a security reason, an ordering trap, a constraint from another gem. Anything longer goes in the commit message.

## Telemetry

**What we collect is listed in [Avo telemetry: what we collect](https://linear.app/avo-hq/document/avo-telemetry-what-we-collect-28974df26d42) on Linear.** Add a metric there before adding it to the collector, and keep the list out of this repo.

`Avo::Services::TelemetryService.avo_metadata` is two halves: `structural_metadata`, parsed out of `app/avo` with Prism, and `runtime_metadata` (menus, cache, config, plugins), read from live objects.

**Structural counts never read live Avo objects.** `HqReporter.report` runs inside `Thread.new` (see `InitializesAvo#init_app`), and `Avo::Current` is an `ActiveSupport::CurrentAttributes`, which is per-thread. In that thread `Avo::Current.resource_manager` and `Avo::Current.app` are both nil. The pre-4.x runtime collector raised on every single call for exactly that reason, plus two more: it read `Avo::Current.app.dashboard_manager` (nil since dashboards moved to the avo-dashboards gem) and called `get_field_definitions` / `get_actions`, which are instance methods, on resource *classes*. HQ received nothing but error payloads. `Avo.plugin_manager` is safe to read there: it is a module-level memo, not a `Current` attribute.

**Prism is used but stays out of `avo.gemspec`.** It has shipped as a default gem since Ruby 3.3 (0.19.0 there, 1.5.1 on 3.4, 1.8.1 on 4.0), and default gems remain requirable under Bundler with no Gemfile entry. Declaring it would force every user through a 635 KB download and a roughly 12 second native-extension build for a parser already in their Ruby. Keep the `rescue LoadError` around the require and the `return {} unless defined?(Prism)` in `StaticCollector`: Ruby 3.2 has no prism, and distro-packaged Rubies sometimes split default gems into separate OS packages. Collector output is identical on 0.19.0 and 1.9.0, so no version floor is needed.

**Static counts are a lower bound, not a census.** A field declared in a loop counts once, a field behind a conditional counts always, and resources shipped by a gem are invisible. A field wired by a symbol that a gem registers (`as: :money`) is counted, but not recognized as custom, since that would need a registry of gem field types we do not have.

## Translations

When you touch translations (any key in `lib/generators/avo/templates/locales/*.yml`), fill in the other languages before declaring done:

```sh
bundle exec i18n-tasks translate-missing --backend=openai
```

It needs `OPENAI_API_KEY` in the environment; if it is not set, ask the developer to run the command instead of skipping it.

## Logging in (development & testing)

The dummy app at `spec/dummy` uses Devise for authentication. Avo is mounted at `/admin` and is wrapped in an `authenticate :user, ->(user) { user.is_admin? }` block, so you need an admin user to reach it.

#### Development (browser / `bin/dev`)

1. Seed the database to create the admin user:

   ```sh
   cd spec/dummy && rails db:seed
   ```

2. Visit `/users/sign_in` and log in with:
   - Email: `hi@avohq.io`
   - Password: `secreto` (override with the `AVO_ADMIN_PASSWORD` env var)

3. The admin panel lives at `/admin`.

#### Testing (RSpec + Capybara/Cuprite)

Do not drive the sign-in form in tests. Use the Devise/Warden test helpers instead:

- System & feature specs: `login_as(admin, scope: :user)` (Warden test mode is enabled in `spec/support/devise.rb`).
- Controller specs: `sign_in admin` (Devise's `ControllerHelpers`).
- Get an admin user from the shared context: `include_context "has_admin_user"`, which exposes `admin` via `create(:user, roles: {admin: true})`. The mix-in `TestHelpers::DisableAuthentication` (`spec/support/controller_routes.rb`) wires this up automatically.

## Cursor Cloud specific instructions

Avo is a Ruby on Rails admin-panel **engine/gem**. There is no standalone app; you
develop and test it through the bundled dummy Rails app in `spec/dummy`. All
commands below are run from the repo root unless noted.

### Toolchain (already installed in the VM snapshot)
- Ruby `3.3.1` via `rbenv` (initialized in `~/.bashrc`; available in any login shell).
- Node + Yarn (classic) are pre-provisioned on `PATH`.
- `overmind` (used by `bin/dev`) and `foreman` are installed globally.
- PostgreSQL 16 is installed locally. `pg_hba.conf` is configured to `trust`
  `127.0.0.1`/`::1`, so the app connects as user `postgres` with an empty password
  (matching `spec/dummy/config/database.yml` defaults).

The update script only refreshes dependencies (`bundle install`, `yarn install`).
Everything below (starting Postgres, DB schema/seed, asset builds, running the
server) is NOT done by the update script — do it yourself.

### Start Postgres (needed every fresh VM boot; it does not auto-start)
```
sudo pg_ctlcluster 16 main start
```

### The license key
The commands below pass `AVO_LICENSE_KEY=license_123`. That is not a valid key. It only works here because
nothing in avo core needs a paid feature. The paid gems (dynamic filters, dashboards, kanban, and the rest) do,
so for them use a real key from the environment and never override it with `license_123`: their specs fail with
no mention of the license.

### First-time / after-schema-change database setup
The dev DB and test DB are part of the snapshot, but if missing or stale:
```
# Development DB
AVO_LICENSE_KEY=license_123 bin/rails db:create
AVO_LICENSE_KEY=license_123 bin/rails db:migrate
AVO_LICENSE_KEY=license_123 AVO_ADMIN_PASSWORD=secret bin/rails db:seed
# Test DB (schema only — load separately, migrate does not target it)
AVO_LICENSE_KEY=license_123 RAILS_ENV=test bin/rails db:schema:load
```
Seeding creates an admin login: `hi@avohq.io` / `secret` (the email is hardcoded in
`spec/dummy/db/seeds.rb`; the password comes from `AVO_ADMIN_PASSWORD`, else `secreto`).

### Build assets (required before running the server or system tests)
```
yarn build:js
yarn build:css
yarn build:custom-js
```
`bin/dev` runs these as `--watch` processes, so during normal development they
rebuild automatically.

### After pulling/merging main (non-obvious gotchas)
- The dev group includes `actual_db_schema`, which treats migrations from other
  branches as "phantom" and can roll them back / hide them after a branch switch or
  merge. Symptom: the app raises `ActiveRecord::PendingMigrationError` while
  `bin/rails db:migrate` / `db:migrate:status` claim nothing is pending. Fix by
  reloading the dev DB from the (up-to-date) `schema.rb`:
  ```
  AVO_LICENSE_KEY=license_123 RAILS_ENV=development bin/rails db:drop db:create
  AVO_LICENSE_KEY=license_123 RAILS_ENV=development bin/rails db:schema:load
  AVO_LICENSE_KEY=license_123 RAILS_ENV=test bin/rails db:schema:load
  AVO_LICENSE_KEY=license_123 AVO_ADMIN_PASSWORD=secret RAILS_ENV=development bin/rails db:seed
  ```
  Always pass `RAILS_ENV` explicitly and run `db:schema:load` as its own command
  (chaining `db:drop db:create db:schema:load` in one invocation sometimes leaves the
  schema only partially loaded).
- If the server boots with a stale `NoMethodError` on a config setter that exists in
  `lib/avo/configuration.rb`, clear the bootsnap cache: `rm -rf spec/dummy/tmp/cache/bootsnap*`.
- If `bin/dev` reports "Overmind is already running", remove the stale socket: `rm -f .overmind.sock`.

### Run the dummy app
```
AVO_LICENSE_KEY=license_123 bin/dev      # starts web + js/css/custom-js watchers via overmind
```
The server listens on `http://localhost:3030`. Avo is mounted at `/admin`
(root `/` redirects there). Log in with `hi@avohq.io` / `secret`.

Note: `bin/dev` uses a `&>` bashism in its overmind/foreman detection that misfires
under `dash`; this is why `overmind` is installed (the `foreman` fallback branch is
never reached). Do not "fix" `bin/dev` for this.

### Lint
```
bundle exec standardrb        # Ruby (StandardRB) -- note: .standard.yml sets `fix: true`, so this auto-fixes files
bundle exec erb_lint --lint-all   # ERB
yarn lint:js                  # JS -- see caveat below
```
The JS lint config (`.eslintrc.json`) is the legacy eslintrc format. `package.json` pins
ESLint v9, which defaults to flat config, so `yarn lint:js` sets
`ESLINT_USE_FLAT_CONFIG=false`. A bare `yarn eslint app/javascript` stops at "couldn't
find an eslint.config file". ESLint 10 drops eslintrc, so the config moves to flat config
before that bump. CI does not lint JavaScript: the `runner / eslint` job in
`.github/workflows/lint.yml` is skipped on every run, because its `if` reads
`github.env.file_exists`, which nothing sets. Do not "fix" this by changing the pinned version.

### Tests
Tests run against `RAILS_ENV=test` with `AVO_LICENSE_KEY=license_123` (see "The license key" above for
why that value is enough for avo core and nothing else).
```
bin/test            # everything (slow)
bin/test unit       # feature + controller + component (fast)
bin/test system     # system/browser tests (builds assets first, slow)
bin/test ./spec/requests/avo/home_request_spec.rb   # single file
```
System tests use `cuprite` (headless Chrome). DB-backed specs need the test DB
schema loaded (see above).