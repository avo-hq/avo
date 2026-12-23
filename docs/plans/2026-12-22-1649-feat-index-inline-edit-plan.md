---
title: Inline edit on the Index table - Plan
type: feat
date: 2026-12-22
topic: index-inline-edit
artifact_contract: ce-unified-plan/v1
product_contract_source: ce-brainstorm
execution: code
---

# Inline edit on the Index table - Plan

## Goal Capsule

- **Objective:** An admin fixes one value on a list where they see it, and is still on that list afterwards.
- **Means:** A pencil in the table cell opens the edit form's own input for that field (KTD1).
- **Authority:** Requirements win on behavior, KTDs on mechanism.
- **Stop when:** a save would have to skip a policy, a validation or a field's save rules.
- **Execution:** one PR on avo-hq/avo, plus one docs PR on avo-hq/docs.avohq.io.
- **Open blockers:** none.

## Product Contract

### Summary

Hovering an editable cell on a resource's main Index table shows a pencil. It opens the field's edit input at the cell,
with a check to save and an x to cancel. It is off until a developer turns it on.

### Problem Frame

Changing one value today takes a trip to the edit page and back, which loses the admin's place in the list.
Issue avo-hq/avo#1112 asks for this. No specific user or field was named, so demand across all fields is an assumption.

### Key Decisions

- **Inline cell edit only.** Bulk edit has its own requirements and code on `adrianthedev/bangalore-v1`.
  (session-settled: user-directed - chosen over bulk edit or both together: it is the part nobody had designed)
- **The developer opts in.** Governs R1, R2. (session-settled: user-directed - chosen over on for everyone and
  field-by-field opt in: no existing panel changes by surprise)
- **A pencil starts the edit.** Governs R4, R5. (session-settled: user-directed - chosen over double-click and a table
  edit mode: it is visible, and a row click still opens the record at once)
- **Free, in Avo core.** (session-settled: user-directed - chosen over a paid gem: cells, inputs and the save path
  already live there)
- **Any cell the user could change on the edit page.** Governs R3. (session-settled: user-directed - chosen over a fixed
  list of field types)
- **Saves behave as the edit page's do, and the row stays put.** Governs R6, R7, R8, R9. (session-settled:
  user-approved - chosen over rules of its own: one set of rules for a record)

### Requirements

**Turning it on**

- R1. Inline editing is off by default. `self.inline_edit` turns it on or off for a resource, and `config.inline_edit`
  sets the default for every resource.
- R2. `inline_edit: false` on a field keeps its cells as they are.

**Which cells**

- R3. A cell gets the pencil when the current user could change that field on that record's edit page.

**Editing**

- R4. The pencil shows on hover and on keyboard focus, and always on a device without hover. Clicking elsewhere on the
  row still opens the record.
- R5. The input opens at the cell, growing past it when the input needs more room. The check or Enter saves. The x or Esc
  cancels. One cell is open at a time.

**Saving**

- R6. A save follows the edit page's policies, validations, field save rules and `confirm_on_save`.
- R7. When a save is refused, the input stays open with what the user typed and shows every error, including one that
  belongs to another attribute.
- R8. After a save the whole row refreshes in place, under the same columns, with its checkbox as it was. It keeps its
  position until the next page load, even when it no longer matches the filter or sort.
- R9. The last save wins when two people edit the same cell.

### Acceptance Examples

- AE1. Covers R3. A field declared `as: :badge` for display and `as: :select` for forms shows a badge, and its pencil
  opens the select.
- AE2. Covers R3. A record whose policy refuses `update?` has no pencils, while the row next to it does.
- AE3. Covers R7. A record that is missing its required name refuses a country change and shows the name's error.
- AE4. Covers R8. With a filter on stage "Idea", changing a row's stage to "Done" leaves the row there, showing "Done".

### Scope Boundaries

- Deferred: tables inside another record's page, the grid view, the map view, the Show page, bulk edit.
- Deferred: a warning when someone else changed the record.
- A field's `react_on` does not run inline, because only one field is on the form.

## Planning Contract

### Key Technical Decisions

- KTD1. **Reuse the `edit` and `update` actions, with an `inline_edit` param.** Every callback, policy, field rule and
  `save_record` override then applies without being repeated. The response hooks (`update_success_action`,
  `update_fail_action`) do not run, because their redirect or edit-page stream has no place in a cell.
- KTD2. **Decide eligibility from the edit form, once per row.** The row builds the resource as its edit form does and
  asks which fields it renders and would save, skipping read-only and association frames. A row needs both
  `edit?` and `update?`, and a writable resource. This finds the form's own declaration when
  a field is declared once per view. Only opted-in resources pay for it.
- KTD3. **The input is a Turbo Frame inside the cell.** A refused save re-renders the frame, and a successful one replaces
  the row, which removes the frame with it. The panel is `position: fixed`, so the table's scroll container does not clip it.
- KTD4. **The refreshed row is found by primary key in the resource's base index query** (`query_scope`). Columns that
  query computes are missing on a record loaded by the edit page. A record it no longer returns has left the resource, so
  its row is removed. Filters, search and the active scope never remove a row (R8). The stream targets the row by the
  param the page sent, because an edit can change the slug.
- KTD5. **The browser sends back what only the page knows:** the column labels, row index and checkbox state. They are
  compared or echoed as text, never used to look up code. The delete link returns to the page in the request's referer.
- KTD6. **Enter saves where the browser submits on Enter.** In a textarea or an editor it stays a new line, and
  Ctrl or Cmd with Enter saves, as on the edit page.

### Risks

- The per-row edit form adds work to an opted-in index. Measure it on the dummy Projects index.
- avo-scopes can change index columns, so the row refresh keeps the `scope` param and applies scopes before it renders.

## Implementation Units

### U1. Options and eligibility

- **Goal:** know which fields of a record can be edited inline.
- **Requirements:** R1, R2, R3. KTD2.
- **Files:** `lib/avo/configuration.rb`, `lib/avo/resources/base.rb`, `lib/avo/fields/base_field.rb`,
  `lib/generators/avo/templates/initializer/avo.tt`
- **Test scenarios:** in U2, through the rendered page.
- **Verification:** U2's specs.

### U2. Pencil in the cell

- **Goal:** render the pencil on eligible cells of the main Index table.
- **Requirements:** R3, R4. **Dependencies:** U1.
- **Files:** `app/components/avo/index/table_row_component.rb`, `table_row_component.html.erb`,
  `field_wrapper_component.rb`, `field_wrapper_component.html.erb`,
  `spec/requests/avo/inline_edit_request_spec.rb`
- **Test scenarios:** off by default, no pencil. On, pencils on editable cells and none on ID, computed, readonly or
  `inline_edit: false` cells. AE2. No pencils in a has_many table.
- **Verification:** the request spec.

### U3. Edit and save

- **Goal:** serve the one-field form, save it, refresh the row.
- **Requirements:** R6, R7, R8, R9. KTD1, KTD3, KTD4, KTD5. **Dependencies:** U1.
- **Files:** `app/controllers/avo/base_controller.rb`, `app/views/avo/base/inline_edit.html.erb`,
  `spec/requests/avo/inline_edit_request_spec.rb`
- **Test scenarios:** AE1. AE3. A save returns the row under the page's columns. A field the user may not edit answers 404.
  A record that leaves the base index query has its row removed. An edit that changes the
  slug replaces the old row. An empty submission saves without an error. `update_using` runs.
- **Verification:** the request spec.

### U4. Browser behavior

- **Goal:** open, place, close and focus.
- **Requirements:** R4, R5, R8. **Dependencies:** U2, U3.
- **Files:** `app/javascript/js/controllers/inline_edit_controller.js`, `app/javascript/js/controllers.js`,
  `table_row_controller.js`, `resource_refresh_controller.js`,
  `app/assets/stylesheets/css/components/inline_edit.css`, `spec/system/avo/group_3/inline_edit_spec.rb`
- **Test scenarios:** open, change, save, still on the list with the new value. Esc leaves the value. AE4.
- **Verification:** the system spec, and screenshots in light and dark.

### U5. Docs and skill

- **Goal:** developers can find and use it.
- **Requirements:** R1, R2.
- **Files:** docs repo `docs/4.0/`, `lib/avo/skills/`
- **Test expectation:** none - prose. `ws audit-skills` and the docs build must pass.

## Verification Contract

- `bundle exec rspec spec/requests/avo/inline_edit_request_spec.rb spec/system/avo/group_3/inline_edit_spec.rb`
- The existing index, form, component and authorization specs stay green.
- `bundle exec standardrb` on changed Ruby files, `yarn build`.
- The pencil and panel are looked at in a browser, light and dark.

## Definition of Done

- Every requirement has a passing test or a named manual check.
- Abandoned code is removed, and no build output is committed.
- The code PR and docs PR are open and linked.
