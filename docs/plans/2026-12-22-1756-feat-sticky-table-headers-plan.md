---
title: Sticky Table Headers - Plan
type: feat
date: 2026-12-22
topic: sticky-table-headers
artifact_contract: ce-unified-plan/v1
product_contract_source: ce-brainstorm
execution: code
---

# Sticky Table Headers - Plan

## Goal Capsule

- **Objective:** People reading a long table in Avo can always see which column a value belongs to, without scrolling back up.
- **Means:** Keep each resource table's column names pinned while the page scrolls. (KTD1, KTD2)
- **Execution profile:** One code pull request and one docs pull request. Merging and releasing stay with the maintainer.
- **Stop condition:** Stop if neither mechanism can pin the original header without breaking sideways scrolling.
- **Product authority:** avo-hq/avo#1116 and the scope the maintainer confirmed in the brainstorm.
- **Open blockers:** None.

---

## Product Contract

### Summary

Every resource table keeps its column names pinned below the navbar and breadcrumbs while the page scrolls.
It is on by default, and one app-wide setting turns it off.

### Problem Frame

Index tables show 24 rows by default and can show more.
The column names scroll away after a few rows, so people guess what a value means or scroll back up to check.
Wide tables make this worse, because many columns hold similar values such as counts and dates.

The request has been open since 2022.
The table sits in a container that scrolls sideways, and CSS sticky positioning attaches to that container instead of the page.
A workaround posted in the issue clones the header, which would duplicate the select-all checkbox, sort links and chart popovers along with their IDs.

### Key Decisions

- **On by default, with a setting to turn it off** (session-settled: user-directed, chosen over opt-in: everyone benefits without finding the option). Governs R9, R10.
- **The page keeps scrolling** (session-settled: user-directed, chosen over a table that scrolls in its own area, and over pinning only tables that fit: it changes existing pages the least and still covers wide tables). Governs R1, R3.
- **Only the column names stay pinned, on every screen size** (session-settled: user-approved, chosen over also pinning the title, controls and toolbar: that is the common convention and it leaves more room for rows). Governs R1, R2.
- **Association tables are included** (session-settled: user-directed, chosen over index pages only: the behavior is the same everywhere). Governs R4, R5.

### Requirements

**Pinning**

- R1. While the page scrolls through a resource table, its column names stay visible directly below the navbar and breadcrumbs, including when the breadcrumbs wrap to a second line.
- R2. The title, description, controls, scopes, search and filters scroll away as they do today.
- R3. The pinned column names stay lined up with their columns when a wide table scrolls sideways, in left-to-right and right-to-left layouts.
- R4. The behavior applies to every resource table: index pages, association tables, and the table beside a map view.
- R5. A pinned header stops at the end of its own table, so two tables on one page never stack headers.

**Existing table behavior**

- R6. Select-all, sorting, column tooltips and column chart popovers keep working from the pinned header.
- R7. The "select all matching" message stays visible with the pinned header.
- R8. Moving through rows with the keyboard never leaves the focused row hidden behind the pinned header.

**Configuration and upgrade**

- R9. Sticky headers are on by default.
- R10. One app-wide setting turns them off, and tables then behave as they did before this change.
- R11. The "Back to top" button does not cover the pinned column names.
- R12. The upgrade documentation tells apps with their own table template or custom table CSS what changed and how to turn it off.

### Acceptance Examples

- AE1. **Covers R1, R2.** Given an index page with more rows than fit on screen, when the user scrolls past the header, then the column names sit directly below the breadcrumbs and the page title is out of view.
- AE2. **Covers R3.** Given a table wider than its card with its header pinned, when the user scrolls the table sideways, then each column name stays above its own values.
- AE3. **Covers R5.** Given a record page with two association tables, when the user scrolls from the first into the second, then the first header leaves with its table before the second one pins.
- AE4. **Covers R6, R7.** Given a table with several pages of records and its header pinned, when the user selects all rows from the pinned checkbox, then every row on the page is selected and the "select all matching" message is visible.
- AE5. **Covers R8.** Given a pinned header, when the user moves focus up to a row above the visible area, then that row appears in full below the header.
- AE6. **Covers R10.** Given the setting is off, when the user scrolls past the header, then the column names scroll away.

### Scope Boundaries

- A bar that appears while rows are selected and offers their actions is a follow-up.
- Pinning the first column during sideways scrolling is not included.
- A per-resource setting is not included.
- The sideways scrollbar stays at the bottom of the table.
- Dashboard table cards keep their existing sticky header.

### Sources / Research

- Table markup: `app/components/avo/view_types/table_component.html.erb`, `app/views/avo/partials/_table_header.html.erb`.
- Table and card styles: `app/assets/stylesheets/css/table.css`, `app/assets/stylesheets/css/components/ui/card.css`.
- Pinned page chrome: `app/assets/stylesheets/css/components/breadcrumbs.css`, `app/assets/stylesheets/css/components/back_to_top.css`.
- Keyboard row focus: `app/javascript/js/controllers/index_row_navigator_controller.js`, with scroll padding in `app/assets/stylesheets/css/scrollbar.css`.
- Nielsen Norman Group recommends freezing header rows on tables larger than the screen: https://www.nngroup.com/articles/data-tables
- react-admin pins header rows by default: https://marmelab.com/react-admin/Datagrid.html
- A Filament plugin moves the original header instead of cloning it: https://packagist.org/packages/majid-shafik/filament-table-sticky-header
- Browser support for single-axis scroll containers: https://caniuse.com/mdn-css_at-rules_supports_named-feature_single-axis-scroll-container
- Chrome's guide to the feature and its detection: https://developer.chrome.com/blog/single-axis-scroll-containers-ready-for-testing

---

## Planning Contract

**Product Contract preservation:** Product Contract unchanged. KTD1, KTD2 and KTD5 answer the brainstorm's two deferred questions, so that section was removed.

### Key Technical Decisions

- KTD1. **Use native CSS sticky where the browser supports single-axis scroll containers.** The table wrapper scrolls sideways and clips vertically, so the header sticks to the page. Caniuse lists support in Chrome and Edge 154+ and Safari 27.3+, and none in Firefox. Detect it with `named-feature(single-axis-scroll-container)`, because a plain `overflow` check only tests parsing. Governs R1, R3, R5.
- KTD2. **Elsewhere, move the original header's cells with `position: relative` and a `top` offset set by a Stimulus controller.** The cells move because Safari does not move a relatively positioned `thead`. Cloning would duplicate controls and IDs. A transform would misplace the chart popovers, because Firefox ignores transforms when it positions an anchored popover. The offset is clamped to the table's own height. Skipping the fallback would leave every Firefox user without the feature. Governs R1, R3, R5, R6.
- KTD3. **Measure the breadcrumbs instead of assuming a height.** The same controller observes their size and publishes the pinned offset as a CSS variable, since they can wrap. Both mechanisms read that variable. The controller also marks when a header is pinned, so CSS can hide the breadcrumbs' fade strip, which would otherwise wash out the column names. Governs R1.
- KTD4. **Give rows, and the links, buttons and inputs inside them, a scroll margin equal to the space the breadcrumbs and pinned header cover.** The browser uses the focused element's own margin when someone tabs to it, so a margin on the row alone is not enough. The page's scroll padding already allows for the navbar, so existing `scrollIntoView` calls stay as they are. Governs R8.
- KTD5. **Name the setting `config.sticky_table_headers`, a boolean that defaults to `true`.** `back_to_top` is a hash because it has a threshold; this has one value. When false, the table renders without the class and controller. Governs R9, R10.
- KTD6. **Pin the "select all matching" message with the same offset as the header.** It stays outside the `thead`, so the targets used by `item-select-all` do not change. Governs R7.

### High-Level Technical Design

```mermaid
flowchart TB
  A[Table renders] --> B{sticky_table_headers on?}
  B -->|no| C[Header scrolls away as before]
  B -->|yes| D[Controller measures breadcrumbs and header]
  D --> E{Single-axis scroll containers supported?}
  E -->|yes| F[CSS sticky pins header and message]
  E -->|no| G[Controller offsets header and message on scroll]
```

### Assumptions

- Apart from the table's own wrapper, the only ancestor that is a vertical scroll container is the map view's `overflow-auto` table column, which U1 changes. U1 checks the other pages in the browser.
- Ejected table templates keep their old behavior until the host copies the new markup.

### Risks

- The header needs an opaque background and must layer above floating row controls and below the breadcrumbs (`z-40`).
- `th` corner radii can let rows show through at the edges of the pinned header.
- Vertical clipping could cut off content that relied on the wrapper's vertical overflow. Row menus and focus rings need a visual check.
- The installed test browser is Chrome 159, which takes the native path. The fallback needs a run in real Firefox.

---

## Implementation Units

One pull request on avo-hq/avo, plus one docs pull request on avo-hq/docs.avohq.io.

### U1. Setting and native pinning

- **Goal:** Pin the header with CSS in supporting browsers, controlled by the setting.
- **Requirements:** R1, R2, R3, R4, R5, R6, R9, R10; KTD1, KTD3, KTD5
- **Dependencies:** None
- **Files:** `lib/avo/configuration.rb`, `lib/generators/avo/templates/initializer/avo.tt`, `app/components/avo/view_types/table_component.html.erb`, `app/components/avo/view_types/map_component.html.erb`, `app/assets/stylesheets/css/table.css`, `app/assets/stylesheets/css/components/breadcrumbs.css`, `app/javascript/js/controllers/sticky_table_controller.js`, `app/javascript/js/controllers.js`, `spec/system/avo/group_2/sticky_table_header_spec.rb`
- **Approach:** Add a BEM modifier and the controller to the table wrapper only when the setting is on. Follow `tabs_overflow_controller.js` for the resize observer. When the setting is on, the map view's table column drops `overflow-auto` for `min-w-0`, so the table's own wrapper is the only sideways scroller.
- **Execution note:** Start with a failing system spec for AE1.
- **Test scenarios:**
  - Covers AE1. Scroll a long index table past its header; the header's top equals the breadcrumbs' bottom and the title is out of view.
  - Covers AE2. Scroll a wide pinned table sideways; a header cell and its body cell share the same left edge.
  - Covers AE3. Scroll past the end of the first association table; its header leaves with it.
  - Covers AE6. With the setting off, the header scrolls out of view.
  - Covers R4. Scroll the table beside a map past its header; the header pins below the breadcrumbs.
- **Verification:** The spec passes, and light, dark, RTL and phone-width renders look correct, with the pinned names at full contrast below the breadcrumbs.

### U2. Fallback for other browsers

- **Goal:** Give Firefox and older browsers the same behavior.
- **Requirements:** R1, R3, R5, R6; KTD2
- **Dependencies:** U1
- **Files:** `app/javascript/js/controllers/sticky_table_controller.js`, `app/assets/stylesheets/css/table.css`
- **Approach:** When native support is missing, set the header's clamped `top` offset from a passive scroll listener, at most once per animation frame. Remove listeners and offsets on disconnect.
- **Test scenarios:**
  - In Firefox, repeat AE1, AE2 and AE3.
  - In Firefox, open a column chart popover from the pinned header; it appears beside its button.
  - In Firefox, navigate away and back through the Turbo cache; no stale offset remains.
- **Verification:** A manual browser run, because the suite only drives Chrome. A Chrome spec cannot catch a Firefox layout regression.

### U3. Selection, keyboard and Back to top

- **Goal:** Keep the surrounding table behavior usable with a pinned header.
- **Requirements:** R6, R7, R8, R11; KTD4, KTD6
- **Dependencies:** U1, U2
- **Files:** `app/components/avo/view_types/table_component.html.erb`, `app/assets/stylesheets/css/table.css`, `app/assets/stylesheets/css/components/back_to_top.css`, `spec/system/avo/group_2/sticky_table_header_spec.rb`
- **Approach:** Pin the "select all matching" message with the header in both the native and fallback paths; it keeps covering the column names while shown, as it does today. Measure the "Back to top" pill against the pinned header first, and move the pill only if they overlap.
- **Test scenarios:**
  - Covers AE4. Tick the pinned select-all checkbox; every row is selected and the message is within the viewport.
  - Covers AE5. Move focus up to a row above the visible area; its top is at or below the header's bottom.
  - Covers R8. In an association table, press Shift+Tab to a control in a row above the visible area; its top is at or below the header's bottom.
- **Verification:** Existing select-all, row navigation and sorting specs pass, and the chart popover opens beside its pinned button.

### U4. Documentation and skills

- **Goal:** Tell developers what changed and how to turn it off.
- **Requirements:** R12
- **Dependencies:** U1
- **Files:** `lib/avo/skills/avo-admin-config/SKILL.md`, `lib/avo/skills/avo-index-views/SKILL.md`; in the docs repository, `docs/4.0/customization.md`, `docs/4.0/customization-api.md`, `docs/4.0/upgrade.md`
- **Test expectation:** none -- documentation only.
- **Verification:** The docs site builds and `ws audit-skills` passes.

---

## Verification Contract

| Check | Command or method | Covers |
| --- | --- | --- |
| New behavior | `bin/test ./spec/system/avo/group_2/sticky_table_header_spec.rb` | U1, U3 |
| Existing table behavior | The select-all, row navigation, sorting, has-many and map specs under `spec/system/avo` | U1, U3 |
| Fallback | Browser run in Firefox | U2 |
| Appearance | Screenshots in light, dark, RTL and phone width | U1, U3 |
| Ruby and ERB style | `bundle exec standardrb`, `bundle exec erb_lint --lint-all` | U1 |
| Skills and docs | `ws audit-skills`, `npx vitepress build docs` | U4 |

## Definition of Done

- Every requirement R1 to R12 is met, or its gap is stated in the pull request.
- The new spec fails without the change and passes with it.
- The fallback has been exercised in Firefox, or the pull request says it was not.
- Code from abandoned attempts is removed, and no built assets are committed.
- The code and docs pull requests are open and link to each other.
