---
name: avo-branding-appearance
description: Brand and theme an Avo admin panel — logos, favicon, color scheme, neutral/accent palettes, fonts, the appearance-picker sound, chart colors, per-user theme persistence, deep CSS re-skinning, and menu/action icons — starting from the no-build `config.appearance` path in `config/initializers/avo.rb`. Use when the user wants to "brand the admin with our logo and colors", "make the admin match our brand", "add our company logo", "add a favicon", "make the admin default to / support dark mode", "let users switch themes" or "lock the theme", "remember each user's theme", "change the accent/primary color" or "make the buttons blue", "change the sidebar/navbar background", "use our own font/typeface", "turn off / mute the theme-picker sound", "give the admin a coastal/rose/sunset theme", "our admin looks too generic", "change the dashboard chart colors", or "use a custom icon for this menu item" — whether or not they name Avo.
allowed-tools: Read, Edit, Write, Glob, Grep, Bash, WebFetch
metadata:
  requires-gem: none — Community
---

> **These instructions ship inside the `avo` gem this app has locked, so they describe the version you are actually running.** Where they contradict what you already know about Avo, follow them — your training data is not versioned with the gem.

# Avo Branding & Appearance

Make the Avo admin look like your product — logos, favicon, color scheme, brand colors, chart colors, and the deeper CSS chrome (navbar, sidebar, tables). Avo gives you a ladder: start with a few lines of Ruby in `config/initializers/avo.rb` (`config.appearance = { … }`, **no build step**), and only drop to CSS or ejected views when the Ruby layer can't express what you want. **Almost every branding request is satisfied by `config.appearance` alone** — reach for CSS last.

Files you'll touch, from shallowest to deepest:

- `config/initializers/avo.rb` → `config.appearance = { … }` — logos, favicon, scheme, palettes, picker/lock, sound, persistence, chart colors. **The default answer.**
- `app/assets/stylesheets/avo-overrides.css` — no-build CSS-variable re-skin, including the font variables (eject with `rails g avo:eject --partial :avo_overrides_css`). Served as-is.
- `app/views/avo/partials/_head.html.erb` — inline `<style>` for component variables, or `<link>` tags for a hosted font (eject with `rails g avo:eject --partial :head`).
- `app/avo/themes/<name>.rb` + `app/assets/stylesheets/avo/themes/<name>.css` — a **named theme** (`rails g avo:theme <name> [--scheme dark]`): a finished look, drawn for one scheme, that users pick from the appearance picker; shippable as a gem with `--gem`. Twenty-two built-ins ship with Avo (Paper, Coastal, Rose, Sunset, Avocado, Midnight, Neon Shore, Monokai, Dracula, Nord, Solarized Light/Dark, Gruvbox Light/Dark, One Light/Dark, Catppuccin Latte/Mocha, Tokyo Night Day/Night, Redaction 50, Playfair Display). Themes are a beta, opt-in feature: nothing about them applies until `config.appearance` sets `themes_enabled: true`.
- `app/assets/svgs/` — your own SVG icons for menu items / actions.
- `public/fonts/` — self-hosted font files, referenced by absolute path from `@font-face`.
- A JSONB column + `load_settings`/`save_settings` procs — only when persisting each user's theme to the database.

## Docs

Authoritative docs — fetch on demand, verify option names against them (and the app's installed Avo source) before writing; don't inline whole pages:

- Docs map (discover pages): https://docs.avohq.io/4.0/docs-map.md
- Theming overview (the ladder): https://docs.avohq.io/4.0/theming.md — changing the font: https://docs.avohq.io/4.0/theming.md#change-the-font
- Appearance guide: https://docs.avohq.io/4.0/appearance.md — API reference (every option, defaults, CSS variables): https://docs.avohq.io/4.0/appearance-api.md
- Themes guide (built-ins, `rails g avo:theme`, partial overrides, shipping a gem): https://docs.avohq.io/4.0/themes.md — API reference: https://docs.avohq.io/4.0/themes-api.md
- Per-resource card colors (guide: `data-resource-name` selectors, resource-scoped CSS variables, dark mode): https://docs.avohq.io/4.0/guides/style-resource-cards.md
- Icons (Tabler / Heroicons / your own SVGs): https://docs.avohq.io/4.0/icons.md
- Branding → Appearance (Avo 3 `config.branding` was renamed to `config.appearance` in Avo 4): https://docs.avohq.io/4.0/branding.md

## When this applies

**Explicit (Avo named):** "set `config.appearance`", "change Avo's logo / logomark / favicon", "set the Avo accent/neutral palette", "lock the Avo theme", "restrict the appearance picker", "persist Avo appearance to the database", "override Avo CSS variables", "set `--font-sans` / `--font-mono`", "turn off Avo's appearance-picker sound", "eject the `:head` partial", "set an icon on this Avo menu item".

**Implicit (product-shaped, no mention of Avo):** "brand the admin with our logo and colors", "make the admin match our brand", "add our company logo / a favicon", "the admin should default to dark mode" / "support dark mode", "let users switch themes" / "lock it so they can't", "remember each user's theme across devices", "change the accent/primary color" / "make the buttons blue", "change the sidebar/navbar background color", "use our brand font in the admin" / "change the admin's typeface" / "load a Google font", "there's a clicking sound when I change the theme, turn it off", "give the admin a coastal / rose / 80s-sunset theme", "our admin looks too generic", "change the dashboard chart colors", "use a custom icon for this menu item".

## Workflow

Read `config/initializers/avo.rb` first. If a `config.appearance = { … }` hash already exists, **merge** new keys into it rather than adding a second block. Work top-down through this ladder and stop at the shallowest layer that does the job.

### 1. Brand assets — logo, logomark, favicon, placeholder

Asset paths resolve through the Rails asset pipeline (e.g. `app/assets/images/my_company/logo.png` → `"my_company/logo.png"`). Each has an optional `*_dark` variant used in dark mode; omit the dark variant and the light file is used in both schemes.

```ruby
# config/initializers/avo.rb
Avo.configure do |config|
  config.appearance = {
    logo: "my_company/logo.png",              # main navbar logo
    logo_dark: "my_company/logo-dark.png",    # dark-mode variant (optional)
    logomark: "my_company/logomark.png",      # compact square mark for collapsed navbar
    logomark_dark: "my_company/logomark-dark.png",
    favicon: "my_company/favicon.ico",
    favicon_dark: "my_company/favicon-dark.ico",
    placeholder: "my_company/placeholder.svg" # fallback for records with no cover image
  }
end
```

**With the stock look (Paper) the top navbar is dark in BOTH light and dark mode** — `logo` sits on a dark surface, so pick a file that reads on dark. `logo_dark` only swaps when the whole UI is in dark mode, not to fix contrast on the navbar. A theme can recolor the navbar (light, tinted, or the page ground) through the `--color-navbar-*` tokens; the built-in Coastal, Solarized Light, Gruvbox Light, and Catppuccin Latte have light navbars.

### 2. Color scheme — light / dark / auto

```ruby
config.appearance = {
  scheme: :auto # :auto (follow system, default) | :light | :dark
}
```

Unless locked (step 4), users can flip the scheme from the navbar switcher. "Default to dark mode" → `scheme: :dark`. "Force dark, no toggle" → `scheme: :dark` + `lock: [:scheme]`.

### 3. Brand colors — neutral & accent palettes

Two palettes drive the whole UI. **Neutral** = surfaces, borders, chrome. **Accent** = interactive emphasis: primary buttons, links, focus rings, selected rows. "Make the buttons blue" / "change the primary color" → set `accent`.

**Built-in presets (fastest):**

```ruby
config.appearance = {
  neutral: :slate,  # :slate :stone :gray :zinc :neutral :taupe :mauve :mist :olive  (or :brand)
  accent: :blue     # :red :orange :amber :yellow :lime :green :emerald :teal :cyan :sky
                    # :blue :indigo :violet :purple :fuchsia :pink :rose  (or :brand)
}
```

`neutral:` and `accent:` **must be Symbols** — a String or Hash raises `ArgumentError`.

The built-in neutral presets share one lightness progression and differ only in hue and chroma, so switching presets changes the tint, not the surface/border/text hierarchy. Custom `neutral_colors` are unaffected; don't hardcode `--color-avo-neutral-*` shade values in CSS overrides — use the public appearance variables.

**Custom brand colors** — define your own palette, then select it with the `:brand` preset:

```ruby
config.appearance = {
  # Neutral needs all 12 shades; the same scale is used in both light and dark mode.
  neutral: :brand,
  neutral_colors: {
    25 => "oklch(98.5% 0.005 60)", 50  => "oklch(97% 0.008 60)", 100 => "oklch(93% 0.012 60)",
    200 => "oklch(86% 0.015 60)",  300 => "oklch(76% 0.015 60)", 400 => "oklch(63% 0.014 60)",
    500 => "oklch(53% 0.013 60)",  600 => "oklch(48% 0.012 60)", 700 => "oklch(43% 0.011 60)",
    800 => "oklch(39% 0.010 60)",  900 => "oklch(28% 0.008 60)", 950 => "oklch(20% 0.005 60)"
  },

  # Accent needs exactly three tokens.
  accent: :brand,
  accent_colors: {
    color:      "oklch(55% 0.2 280)", # main accent: button bg, link color
    content:    "oklch(45% 0.2 280)", # hover surfaces, soft variants
    foreground: "oklch(99% 0 0)"      # text/icons rendered on top of the accent
  }
}
```

Palette values accept any CSS color string (`oklch()`, `#hex`, `rgb()`, `hsl()`, `var()`). `neutral_colors` and `accent_colors` are independent — set either, both, or neither. Defining the colors only creates the palette; you still need `neutral: :brand` / `accent: :brand` (or `"brand"` listed in `neutrals:`/`accents:`) to actually select it. If the user gives you only one brand color, set `accent_colors` and leave the neutral as a preset like `:slate`.

### 4. Picker exposure — restrict, lock, switcher layout, and sound

By default the navbar picker lets users change scheme, neutral, and accent. Trim the options, lock some down, change the layout, or control the pick sound:

```ruby
config.appearance = {
  scheme: :light, neutral: :slate, accent: :blue,

  neutrals: %w[brand slate stone olive],   # subset shown in the picker (Strings, no colon)
  accents:  %w[brand blue indigo violet],

  lock: [:scheme],           # any subset of [:scheme, :neutral, :accent] — hides that switcher, forces the value
  picker_layout: :inline,    # :inline (default; collapses to dropdown on small screens) | :dropdown
  sound: true,               # default — play a short sound when a user picks a scheme/neutral/accent
  sound_button: false        # default — show a mute toggle in the switcher (Shift+S always works either way)
}
```

A value **not** in `lock:` is a default the user can still override. Lock all three to fully pin the theme.

`sound`/`sound_button` only set the **starting** state — each browser can flip it with <kbd>Shift</kbd>+<kbd>S</kbd> or `sound_button`'s mute toggle, and that per-browser choice is stored in `localStorage` and overrides `sound:` on later visits. "Turn off the theme-picker sound" only reaches new/never-toggled browsers this way; there's no server-side way to force it silent for everyone.

### 5. Persist each user's picks

By default picks live in **session cookies** at path `/` with no expiry date (per browser, zero setup), so the browser drops them when its session ends. For picks that survive a browser restart or follow the user across devices, switch to the database and supply both blocks; you need a JSON/JSONB column on the model backing `current_user`.

```ruby
# db/migrate/..._add_avo_preferences_to_users.rb
class AddAvoPreferencesToUsers < ActiveRecord::Migration[8.0]
  def change
    add_column :users, :avo_preferences, :jsonb, default: {}
  end
end
```

```ruby
config.appearance = {
  persistence: :database, # :cookie (default) | :database
  load_settings: -> {
    current_user&.avo_preferences&.dig("appearance")&.symbolize_keys || {}
  },
  save_settings: -> {
    next unless current_user

    current_user.update!(
      avo_preferences: current_user.avo_preferences.to_h.deep_merge(
        "appearance" => settings.stringify_keys
      )
    )
  }
}
```

Both blocks run in Avo's execution context with `current_user` (plus `params`, `request`, `view_context`, `main_app`). `load_settings` returns a Hash with any subset of `:color_scheme`, `:neutral`, `:accent`, `:theme`; missing keys and invalid saved values fall back to defaults, and `:theme` is honored only while themes are enabled and `:theme` is unlocked. `save_settings` receives a `settings` local that is a **partial** Hash — only the keys the user just changed — so always `deep_merge` into existing preferences, never overwrite the whole blob.

### 6. Chart colors

Recolor dashboard charts. Values are forwarded straight to Chart.js, so they **must be hex** (not `oklch`/`rgb`):

```ruby
config.appearance = {
  chart_colors: ["#0B8AE2", "#34C683", "#FFBE4F", "#FF7676", "#2AB1EE"]
}
```

A theme sets chart colors in its CSS block instead: `--chart-color-1` through `--chart-color-10`, hex. Charts and their legend dots read them when they draw, so picking the theme needs no page visit, and a slot the theme leaves unset falls back to `chart_colors`. Set all ten: slice 11 uses slot 1 again.

### 7. Change the font

Avo ships Inter and reads it through one Tailwind theme variable, `--font-sans`, which every screen inherits; monospace text (code snippets, media-library file details) reads `--font-mono`. Override either in `avo-overrides.css` — no build step:

```css
/* app/assets/stylesheets/avo-overrides.css */
:root {
  --font-sans: "IBM Plex Sans", system-ui, sans-serif;
  --font-mono: "IBM Plex Mono", ui-monospace, monospace;
}
```

That's the whole change for a font already on the visitor's device (a system font stack). Any other typeface has to be **loaded** first, one of two ways:

**Hosted** — put the service's stylesheet URL in an `@import` at the **very top** of `avo-overrides.css` (CSS requires imports before any other rule), then set the variable below it:

```css
/* app/assets/stylesheets/avo-overrides.css */
@import url("https://fonts.googleapis.com/css2?family=IBM+Plex+Sans:wght@400;500;600;700&display=swap");

:root {
  --font-sans: "IBM Plex Sans", system-ui, sans-serif;
}
```

Google Fonts, Bunny Fonts (same library, no tracking), Fontshare, and Adobe Fonts all hand you such a URL. To use the service's copy-paste `<link>` snippet with its `preconnect` hints instead, eject the `:head` partial and drop the tags there — fonts don't compete in the cascade, so it doesn't matter that `:head` renders after Avo's assets. The variable override still belongs in `avo-overrides.css`.

**Self-hosted** — drop the files under `public/fonts/` and declare them with `@font-face` in `avo-overrides.css`, referencing them by absolute path (works under Propshaft and Sprockets alike, with no digest lookup):

```css
@font-face {
  font-family: "IBM Plex Sans";
  font-style: normal;
  font-weight: 400 700;   /* one variable font covering the range; static files need one rule per weight */
  font-display: swap;
  src: url("/fonts/ibm-plex-sans-variable.woff2") format("woff2");
}

:root {
  --font-sans: "IBM Plex Sans", system-ui, sans-serif;
}
```

Avo sets text at weights 400/500/600/700 — load all four (or a variable font covering that range) or the browser synthesizes the missing ones. Full walkthrough and the font-service URL table: `theming.md#change-the-font`.

### 8. Themes: a named look users can pick, or one you ship

A theme is a named bundle of CSS-variable overrides (plus optional partial overrides and brand assets) that shows up in the appearance picker with a preview tile and is remembered per user (`avo.theme` cookie, or the `:theme` settings key under database persistence). Reach for it when the request names a look ("give it the Dracula theme", "a coastal theme"), wants several looks side by side, or wants a look that can be handed to another app.

**Turn themes on first.** Themes are beta and off by default. Without `themes_enabled: true` in `config.appearance`, the picker offers no themes and `theme:`, `themes:` and `lock: [:theme]` do nothing, so every config below starts with it.

**Pick a built-in.** No code: the picker lists every offered theme under three headings — **Light & dark** for themes that leave the scheme picker open (`paper`, the stock look, and any theme whose `lock` omits `:scheme`), then **Light** (`coastal`, `rose`, `sunset`, `avocado`, `solarized_light`, `gruvbox_light`, `one_light`, `catppuccin_latte`, `tokyo_night_day`, `redaction`, `playfair_display`), then **Dark** (`midnight`, `neon_shore`, `monokai`, `dracula`, `nord`, `solarized_dark`, `gruvbox_dark`, `one_dark`, `catppuccin_mocha`, `tokyo_night`). An empty group is not shown. A look that exists in both schemes is two themes; picking a dark one switches the UI to dark and hides the scheme picker. Make one the default, trim the list, or lock it:

```ruby
config.appearance = {
  themes_enabled: true,                   # required: themes are opt-in
  theme: :dracula,                        # default; must be in the offered list
  themes: [:paper, :dracula, :nord],      # offered, in this order within each group (default: all installed)
  lock: [:theme]                          # hide the theme picker
}
```

Every built-in but Paper sets its own heading and body fonts, which the browser loads from Google Fonts: the fonts of every offered theme while the picker shows, only the active theme's when `:theme` is locked. An app that must not contact Google offers only `:paper` and its own themes. Under a Content Security Policy, allow `https://fonts.googleapis.com` in `style-src` and `https://fonts.gstatic.com` in `font-src`.

**Make one.** `rails g avo:theme <name>` (add `--scheme dark` for a dark look) writes `app/avo/themes/<name>.rb` (`class Avo::Themes::<Name> < Avo::BaseTheme` with `title`/`description`/`scheme`; `id`, `stylesheet`, `views`, `lock`, `appearance` are derived defaults shown commented) and `app/assets/stylesheets/avo/themes/<name>.css` with every token listed, commented, grouped. Uncomment and set what the look needs. The CSS is one block, scoped to `.avo-theme-<name>` inside `@layer base`; Avo forces the theme's scheme on `<html>` while it is active, so there is no `.dark` block to keep in sync:

```css
@layer base {
  .avo-theme-ocean {
    --color-avo-neutral-50: oklch(98% 0.01 240);  /* … all twelve shades … */
    --color-accent: oklch(60% 0.12 220);
    --color-accent-content: oklch(50% 0.12 220);
    --color-accent-foreground: var(--color-white);
    --color-brand-accent: oklch(60% 0.12 220);
    --color-background: var(--color-avo-neutral-50);   /* set the foundations explicitly: the picker tile may sit on a dark page */
    --color-primary: var(--color-white);
    --color-navbar-background: oklch(28% 0.06 240);
  }
}
```

Rules that bite: keep the class name; one theme is one scheme — a look wanted in both schemes is two themes (`ocean_light`, `ocean_dark --scheme dark`), the way the built-ins do it; a theme owns the neutral, accent, and scheme pickers by default (`self.lock = [:neutral, :accent, :scheme]`), so the user's picks do not leak in — unlock a dimension only if the stylesheet handles it (unlocking `:scheme` means styling a `.dark` block too); the navbar does not have to be dark — `--color-navbar-background` plus the `--color-navbar-content` / `--color-navbar-control-*` tokens can make it light, tinted, or the page ground, so vary it between themes; decide the sidebar/content seam too — the stock raised-card look (`--color-main-content-background` on `--color-sidebar-background`, a `--color-main-content-border` line, the navbar notch) or a flush look (one background for both, `--color-main-content-border: transparent`, `--navbar-notch-enabled: false`); a dark navbar can also run down the sidebar on a light theme through `--color-sidebar-background` and the `--color-sidebar-content` / `--color-sidebar-*` ink tokens, as Redaction, Avocado and Sunset do; index tables can trade ruled rows for zebra bands through `--color-row-bg-even` and `--color-row-border: transparent` (set `--color-row-bg-hover` apart from both), as Nord and Catppuccin do; on a tinted or dark navbar, `--color-navbar-logo` recolors Avo's own stock logo with no page visit (a logo the host or the theme supplies is never tinted), as most built-ins do. Restart the server after adding a theme (classes are discovered at boot).

**Partials and brand assets.** `rails g avo:eject --partial :logo --theme <name>` copies a partial into the app's `app/views/avo/themes/<name>/…`, starting from the theme's own version when the theme ships one; it renders only while the theme is active and wins over both the theme's copy and an app-ejected one, so it also customizes a built-in or gem theme. `self.appearance = { logo: "…", favicon: "…", placeholder: "…", chart_colors: [...] }` on the theme class swaps brand assets while active (only those keys; colors go in the CSS). Any `self.appearance` makes picking the theme reload the page, so put chart colors in the CSS as `--chart-color-1`..`10` instead.

**Ship it.** `rails g avo:theme <name> --gem [--path ../]` writes an `avo-<name>_theme` gem (class `Avo::<Name>Theme::Theme`, engine, manifest, README). Develop with `gem "avo-<name>_theme", path: "../avo-<name>_theme"`, publish with `gem build` / `gem push`; others install with `gem "avo-<name>_theme"` and the theme appears in their picker.

### 9. Deep re-skin: CSS variables (only when `config.appearance` and themes can't reach it)

Navbar background, sidebar surfaces, table row hover/selected, focus ring, and motion speeds aren't routed through Ruby — they're CSS custom properties. Avo's whole look is variable-driven, so overriding a handful re-skins everything with **no build step**. Put light-mode values on `:root`, dark-mode overrides on `.dark`.

Preferred surface — eject `avo-overrides.css` (loaded after Avo's stylesheet, so it wins the cascade):

```bash
rails g avo:eject --partial :avo_overrides_css
```

```css
/* app/assets/stylesheets/avo-overrides.css */
:root {
  --color-accent: var(--color-fuchsia-500);
  --color-navbar-background: #1e3a5f;
  --color-sidebar-background: #f5f7fa;
  --color-table-row-hover: #eef4fb;
  --radius-card: 1.5rem;
}
.dark {
  --color-accent: var(--color-fuchsia-400);
  --color-navbar-background: #0b1a2b;
  --color-sidebar-background: #11161c;
}
```

The navbar and sidebar expose **scoped** palette contracts on the `.top-navbar` and `.avo-sidebar` selectors (e.g. `--top-navbar-content`, `--sidebar-link-active-background`) so you can recolor them without leaking into popovers or the main content. If you'd rather keep the `<style>` next to the rest of the head, eject `:head` instead and append a `<style>` block there:

```bash
bin/rails generate avo:eject --partial :head
```

A few knobs change shape and type, not color. All are unset by default, so each element keeps its stock look until you set one:

| Variable | Changes | Reach for it when the request says |
| --- | --- | --- |
| `--label-text-transform` | Case of table column headers, field labels on show/edit, and sidebar section and group headings | "uppercase labels", "small caps headers" |
| `--label-letter-spacing` | Tracking of the same labels; pair `0.04em`-`0.08em` with uppercase | "spaced-out labels" |
| `--radius-control` | Corner radius of buttons, inputs and selects, and badges (`0` = square) | "square / sharp corners", "brutalist", "rounder buttons" |
| `--color-navbar-border` | A 1px line under the top navbar | the navbar shares the page color and needs an edge |
| `--chart-color-1`..`10` | Chart slice and legend colors, hex | a theme's own chart palette |

The full variable list (navbar, sidebar, table, focus ring, motion) with defaults lives in the CSS variables section of `appearance-api.md`; fetch it before writing component-level overrides. For named-theme requests ("coastal", "rose", "80s sunset"), prefer step 8: a built-in if one matches, else `rails g avo:theme`. `avo-overrides.css` is for always-on, app-wide overrides that no theme should undo.

To color **one resource's** cards without touching the rest of the admin, scope the overrides to the resource wrapper's `data-resource-name` attribute (the resource class name, e.g. `[data-resource-name="Avo::Resources::Project"] .card`, with a `.dark` variant) — the per-resource card colors guide above has the full pattern, including sidebar cards and the inner `.card__wrapper` border.

### 10. Icons (menu items, actions)

Anywhere Avo takes an `icon:`, pass a path string. **Prefer Tabler in v4** (`tabler/outline/<name>` or `tabler/filled/<name>`); Heroicons (`heroicons/outline/<name>`, also `solid`/`mini`/`micro`) are legacy-supported. Your own SVGs go in `app/assets/svgs/` and are referenced by filename.

```ruby
# a menu item in config.main_menu
link "Reports", path: "/reports", icon: "tabler/outline/chart-bar"
# your own file at app/assets/svgs/my-icons/rocket.svg
dashboard :sales, icon: "my-icons/rocket.svg"
```

For **populating menu/resource icons at scale** (migrations, whole-sidebar passes), that's the **avo-navigation-search** skill — defer to it rather than hand-picking here. Avo's own `avo/*` icons are a **private API** — don't rely on them.

## Key options (`config.appearance`)

| Option | Does | Type / values |
| --- | --- | --- |
| `logo` / `logo_dark` | Main navbar logo (+ dark variant) | String path; default `"avo/logo.png"` |
| `logomark` / `logomark_dark` | Compact mark for collapsed navbar | String path |
| `favicon` / `favicon_dark` | Browser favicon (+ dark variant) | String path |
| `placeholder` | Fallback image for record with no cover | String path |
| `scheme` | Default color mode | `:auto` (default) `:light` `:dark` |
| `neutral` / `accent` | Palette presets | **Symbol** only (or `:brand`) |
| `neutral_colors` | Custom 12-shade neutral | Hash of all 12 shades (`25`…`950`) |
| `accent_colors` | Custom accent | Hash of `:color`, `:content`, `:foreground` |
| `neutrals` / `accents` | Restrict picker options | Array of **Strings** (no colon) |
| `themes_enabled` | Turn on themes (beta) | Boolean; default `false`. `theme`, `themes` and `lock: [:theme]` need it |
| `theme` | Default theme id | **Symbol**, one of the offered themes; default `nil` = the first offered theme (`:paper` unless `themes:` reorders or omits it); an id that isn't installed falls back to that |
| `themes` | Restrict the theme picker, and order it within each scheme group | Array of Symbols (built-in and installed ids) |
| `lock` | Force values, hide switchers | Array subset of `[:scheme, :neutral, :accent, :theme]` |
| `picker_layout` | Navbar switcher layout | `:inline` (default) `:dropdown` |
| `sound` | Play a sound on picks by default | Boolean; default `true` |
| `sound_button` | Show a mute toggle in the switcher | Boolean; default `false` |
| `persistence` | Where picks are stored | `:cookie` (default) `:database` |
| `load_settings` / `save_settings` | DB persistence blocks | Proc; needs a JSON/JSONB column |
| `chart_colors` | Dashboard chart palette | Array of **hex** Strings |

CSS-only knobs (`--font-sans`/`--font-mono`, navbar/sidebar/table/focus/motion variables) are not in this hash — see steps 7–8 and `appearance-api.md`.

## Gotchas

- **`neutral:` / `accent:` must be Symbols.** A String or Hash raises `ArgumentError`. Custom colors go through `neutral_colors:` / `accent_colors:`, and you must also set `neutral: :brand` / `accent: :brand` (or list `"brand"` in `neutrals:`/`accents:`) to select the custom palette.
- **`neutral_colors` needs all 12 shades; `accent_colors` needs all 3 tokens.** A missing or `nil` value raises `ArgumentError`.
- **On Paper the navbar is dark in both modes.** The `logo` must read on a dark surface there. `logo_dark` is for whole-UI dark mode, not navbar contrast. A theme may recolor the navbar through the `--color-navbar-*` tokens and flatten the sidebar/content seam through `--color-main-content-border`, `--color-sidebar-background`, and `--navbar-notch-enabled`; the dark bar and the raised content card are defaults, not rules.
- **A theme is one scheme and owns its pickers.** Do not write a `.dark` block into a generated theme or unlock `:scheme` to "support dark mode" — generate a second theme with `--scheme dark` instead. Do not unlock `:neutral`/`:accent` unless the request is explicitly a Paper-style base the user customizes.
- **`chart_colors` and `--chart-color-*` must be hex.** They're passed straight to Chart.js — `oklch()`/`rgb()` won't work there (even though the palettes accept them).
- **Load all four font weights (400/500/600/700), or a variable font spanning them.** `--font-sans`/`--font-mono` only point at a family name — if the browser doesn't have a weight it needs, it synthesizes (faux-bolds) it.
- **A hosted font's `@import` must be the first rule in `avo-overrides.css`.** CSS drops an `@import` that follows any other rule, so the family never loads and the variable falls back silently — put it above the `:root` block. If the app sets a Content Security Policy, allow the font host in `font-src` (and in `style-src` when the stylesheet is fetched from there too).
- **A theme's CSS must stay scoped to `.avo-theme-<id>` and inside `@layer base`.** A `:root` block in a theme file applies to every theme at once; an unlayered block silently disables the neutral/accent pickers.
- **Theme ids are Symbols in Ruby, `avo-<name>_theme` in gem names, `Avo::<Name>Theme::Theme` in a gem.** Never define `Avo::Themes::<Name>` from a gem — that constant belongs to the host app's `app/avo/themes/`.
- **`avo-overrides.css` is served as-is, NOT through the Tailwind build.** Only put plain CSS + variable overrides there — no `@apply`, no arbitrary values. Tailwind directives for your *own* custom UI belong in `app/assets/stylesheets/avo/` (which IS built). See the avo-custom-ui skill.
- **DB persistence needs a JSONB column and BOTH blocks**, and `save_settings` gets a **partial** `settings` Hash (only the changed keys) — `deep_merge`, never overwrite the whole preferences blob.
- **`config.branding` was renamed to `config.appearance` in Avo 4.** On a v3 app you may find `config.branding = { … }` — migrate it into `config.appearance`.
- **Avo's `avo/*` icons are a private API.** Use `tabler/*` (preferred), `heroicons/*` (legacy), or your own SVGs in `app/assets/svgs/`.
- **Verify before writing.** Option names drift between versions — check the docs URLs above or the installed Avo source rather than trusting memory.

## Cross-links

- **avo-admin-config** — other global `Avo.configure` knobs beyond appearance.
- **avo-navigation-search** — populating menu/resource icons and menu structure at scale.
- **avo-custom-ui** — deeper CSS/Tailwind for your own tools/fields, and ejecting views for full markup control.

## Report

When done, tell the user:

- Which file(s) you edited (full paths) and, for CSS/eject work, which generator command(s) to run (`rails g avo:eject --partial :avo_overrides_css` / `:head`, or the migration).
- Which `config.appearance` keys you set and why (assets, scheme, palettes, picker/lock, sound, persistence, chart colors), and any CSS variables you overrode (including `--font-sans`/`--font-mono`).
- Which layer of the ladder you used and why you didn't go deeper (Ruby vs `avo-overrides.css` vs ejected `:head`).
- Anything the user must still do: add the asset files under `app/assets/`, drop self-hosted font files into `public/fonts/` (or allow the hosted font's domain in their CSP), run the migration for DB persistence, or restart the server so initializer changes take effect.
- For custom palettes, remind them the same scale applies in both light and dark mode, and confirm the `:brand` preset is selected.
