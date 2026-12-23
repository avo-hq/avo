---
title: Inline edit on the Show page - Plan
type: feat
date: 2026-12-23
topic: show-inline-edit
artifact_contract: ce-unified-plan/v1
product_contract_source: ce-plan-bootstrap
execution: code
---

# Inline edit on the Show page - Plan

## Goal Capsule

- **Objective:** An admin fixes one value on a record's page where they read it, and is still at the same place on that
  page afterwards.
- **Means:** The Index pencil and editor, attached to a Show field's value (KTD1).
- **Authority:** Requirements win on behavior, KTDs on mechanism.
- **Stop when:** a save would have to skip a policy, a validation or a field's save rules.
- **Execution:** one PR on avo-hq/avo, plus one docs PR on avo-hq/docs.avohq.io.
- **Open blockers:** none.

## Product Contract

### Summary

A resource with `inline_edit` on gets the pencil on its Show page too. It opens the field's edit input over the value.
After a save, the page shows the new value everywhere, at the same scroll position.

### Problem Frame

avo-hq/avo#3495 asks for this: its author built a pencil by hand inside a field's label. The Index has had inline edit
since avo-hq/avo#5243, which is unreleased, so the same switch can cover both pages without surprising anyone.

### Key Decisions

- **One switch for both pages.** Governs R1. (session-settled: user-directed - chosen over on for everyone: no existing
  panel changes by surprise)
- **The Index interaction, unchanged.** Governs R3, R4. (session-settled: user-directed - chosen over double-click and an
  edit mode; the pencil follows the value and the copy icon, and names its field in a tooltip)
- **Any field the user could change on the edit page.** Governs R2. (session-settled: user-directed - chosen over a fixed
  list of types)
- **Saves behave as the edit page's do.** Governs R5. (session-settled: user-approved - chosen over rules of its own)
- **Free, in Avo core.** (session-settled: user-directed - chosen over a paid gem)

### Requirements

- R1. `config.inline_edit`, `self.inline_edit` and a field's `inline_edit: false` govern the Show page as they do the
  Index.
- R2. A Show field gets the pencil when the current user could change it on that record's edit page, wherever it sits:
  panel, card, sidebar or tab, a lazily loaded tab included.
- R3. The pencil comes right after the value and its copy icon. It shows on hover and keyboard focus, and always on a
  device without hover.
- R4. The check or Enter saves. The x or Esc cancels. One field is open at a time.
- R5. A save follows the edit page's policies, validations, field save rules and `confirm_on_save`. A refused save keeps
  the input open with what was typed and the errors.
- R6. After a save everything on the page that depends on the record is current, the title included, and the field is
  where it was on the screen, with the focus back on its pencil.

### Acceptance Examples

- AE1. Covers R6. Renaming a project from a scrolled page updates the page title and does not move the field.
- AE2. Covers R6. An edit that changes the record's slug lands on the record's new address.
- AE3. Covers R2. A has_one panel on the page has no pencils, while the record's own fields do.

### Scope Boundaries

- Out, as on the Index: records shown inside another record's page (has_one panels, association tables), previews, grid
  and map.
- `react_on` does not run inline.
- After AE2's change of address the page starts at the top.

## Planning Contract

### Key Technical Decisions

- KTD1. **Reuse the inline `edit`/`update` responses.** The pencil's URL says it came from Show
  (`inline_edit[view]=show`), and only the response to a successful save differs.
- KTD2. **`show` decides which fields are editable, once.** The controller's `show` puts the ids on the resource it
  renders, and `SwitcherComponent`, which draws every Show field at any depth, passes the URL on. Associations share the
  `show` action, so it skips them. A lazy tab in a has_one panel loads from the record's own address, so its URL carries
  `in_association`. Previews and action modals never go through it.
- KTD3. **A saved edit refreshes the page, without morphing.** A Turbo page refresh with `scroll="preserve"` keeps every
  dependent part right without knowing it. Morphing would empty loaded lazy frames and undo what Stimulus drew.
  The stream names `method="replace"`, because a host's meta tag can turn morphing on, and carries no request id, because
  Turbo drops a refresh it takes for its own echo.
- KTD4. **The pencil restores its own place.** Lazy frames reload, so the page can briefly be too short for the kept
  scroll. The controller holds the page's height, remembers the saved field and its position, and moves the page by the
  difference when that field connects again and after each frame load, until the user scrolls, clicks or types. It also
  clears Turbo's page cache, which a stream response does not, so Back never shows the old value. When the user has gone to another page before the
  save ends, the reload is dropped. A tab that loads on a click is loaded again.
- KTD5. **A changed slug is a redirect** to the record's new path with `replace`, since a refresh would ask for the old
  one.

### Risks

- The editor is `position: fixed`. A Show ancestor with a transform or containment would misplace it, so look at it in a
  panel, a sidebar and a tab.
- Tall values (trix, key_value) must not stretch the editor's controls.

## Implementation Units

### U1. Which Show fields are editable

- **Goal:** render pencils on eligible Show fields.
- **Requirements:** R1, R2, R3. KTD2.
- **Files:** `lib/avo/resources/base.rb`, `app/controllers/avo/base_controller.rb`,
  `app/components/avo/index/table_row_component.rb`, `app/components/avo/items/switcher_component.rb`,
  `app/components/avo/fields/show_component.rb`, `app/components/avo/field_wrapper_component.rb`,
  `app/components/avo/field_wrapper_component.html.erb`, `spec/requests/avo/inline_edit_request_spec.rb`
- **Test scenarios:** off by default, none. On, editable fields have it, and ID, read-only and opted-out ones do not. None
  for a user who may not update. A field in a lazily loaded tab has it. AE3.

### U2. Save and refresh

- **Goal:** R5 and R6 on the server.
- **Requirements:** R5, R6. KTD1, KTD3, KTD5. **Dependencies:** U1.
- **Files:** `app/controllers/avo/base_controller.rb`, `lib/avo/turbo_stream_actions_helper.rb`,
  `spec/requests/avo/inline_edit_request_spec.rb`
- **Test scenarios:** a save answers with a refresh. AE2. Refused saves are already covered by the shared path.

### U3. Browser behavior and look

- **Goal:** the editor fits a Show value, and the page stays put.
- **Requirements:** R3, R4, R6. KTD4. **Dependencies:** U1, U2.
- **Files:** `app/javascript/js/controllers/inline_edit_controller.js`,
  `app/assets/stylesheets/css/components/inline_edit.css`, `spec/system/avo/group_3/inline_edit_spec.rb`
- **Test scenarios:** AE1, with the focus back on the pencil and the success message shown. A field in a lazily loaded tab
  stays where it was.

### U4. Docs and skills

- **Goal:** the options say they cover both pages.
- **Files:** docs repo `docs/4.0/` (`resources.md`, `resources-api.md`, `customization-api.md`, `field-options-api.md`),
  `lib/avo/skills/`, `lib/generators/avo/templates/initializer/avo.tt`
- **Test expectation:** none - prose. `ws audit-skills` and the docs build must pass.

## Verification Contract

- `bundle exec rspec spec/requests/avo/inline_edit_request_spec.rb spec/system/avo/group_3/inline_edit_spec.rb`
- Existing show, tabs, field and authorization specs stay green.
- `bundle exec standardrb` and `erb_lint` on changed files, `yarn build`.
- Looked at in a browser: text, badge, trix, key_value, sidebar, tab, light and dark.

## Definition of Done

- Every requirement has a passing test or a named manual check.
- Abandoned code is removed, and no build output is committed.
- The code PR and docs PR are open and linked.
