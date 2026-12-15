---
title: Avo 2 to 4 upgrade feedback (AVO-2089) - Plan
type: fix
date: 2026-12-15
artifact_contract: ce-unified-plan/v1
product_contract_source: ce-plan-bootstrap
execution: code
---

# Avo 2 to 4 upgrade feedback (AVO-2089) - Plan

## Goal Capsule

- **Objective:** A team moving an Avo 2 or Avo 3 app to Avo 4 can open a record whose `has_one` has no inverse, sees its loose fields in cards next to declared panels, and reads docs and agent skills that describe `explicit_authorization`, the removed action `fail` and the Avo 2 path the way Avo 4 actually behaves.
- **Means:** two small fixes in avo core (KTD1, KTD2) plus text changes to the docs site and to the shipped skills that repeat the wrong claims (KTD3).
- **Authority:** R-IDs win on behavior, KTDs on mechanism. Nothing in this plan is session-settled; KTD2 and KTD3 rest on recommendations the user has not confirmed, recorded under Assumptions.
- **Stop conditions:** stop and report if the foreign-key fallback (KTD1) cannot link the created record through the existing create path, or if restoring the root wrapping (KTD2) changes a page beyond adding the card around root-level loose fields.
- **Execution profile:** three repositories, one PR each. Avo core (`avo/`, avo-hq/avo) holds U1, U2 and the core skill edits in U5a. The docs site (`docs/`, avo-hq/docs.avohq.io) holds U3, U4 and the docs part of U5. The workspace (avo-hq/workspace) holds the `avo-authorization` skill edit in U5. Work happens in the scratch worktrees under `/home/bob/.cache/avo-2089/`, never in the user's checkouts.
- **Finish and ship:** the running pipeline pushes all three branches, opens the PRs with the core PR linking the other two, and watches CI. Merging stays with the user, and the core PR merges only after the user has seen the U2 before and after screenshots.

---

## Product Contract

### Summary

Guard the `has_one` Create link against a missing inverse and still link the new record to its parent. Wrap root-level loose fields in a card whether or not the resource declares panels, as Avo 3 did. Correct the docs and skills that say `explicit_authorization = false` allows any missing policy method, add the removed `fail` to the Avo 2 to 3 guide, and tell Avo 2 apps how to reach Avo 4.

### Problem Frame

A customer moved a 130-resource marketing CMS from Avo `2.27` straight to Avo 4 (AVO-2089). Avo 2 never needed an inverse on a `has_one`, so most of theirs have none, and every empty one now raises on the show page. Most of their resources mix root fields with panels, which Avo 3 wrapped and Avo 4 leaves bare. They set `explicit_authorization = false` expecting the docs' promise that missing methods are allowed, and search came back empty. A leftover `fail` in their actions raised, and the upgrade guides assume an Avo 3 starting point.

### Requirements

**Core behavior**

- R1. A record whose `has_one` panel is empty renders its show page and the Create link even when Rails finds no inverse for the association.
- R2. A record created from that Create link is linked to the parent when the child model has a `belongs_to` on the same foreign key.
- R3. On show and edit, every run of root-level standalone fields renders inside a card, whether or not the resource declares a `panel`.

**Docs and skills**

- R4. Docs and shipped skills state that `explicit_authorization` covers a missing policy class and association rules only, and that a Pundit policy missing a resource method (`index?`, `show?`, `search?`, `reorder?`, `destroy?` and the rest) or a file rule refuses whatever the setting says. They keep the one exception the docs' Action Policy section already names: a `has_one` field's Create link shows and links the new record unless `create_{field}?` denies, whatever the setting says.
- R5. The Avo 2 to 3 upgrade guide says the action `fail` method was removed in favor of `error`, and that a leftover `fail` now raises.
- R6. The Avo 3 to 4 upgrade guide, its agent prompt and the `avo-update` skill tell an Avo 2 app to apply the Avo 2 to 3 guide first.
- R7. The fields-layout page (`docs/4.0/fields-layout.md`) and the upgrade timeline (`docs/4.0/upgrade.md`) describe the R3 behavior.

### Scope Boundaries

- Changing `explicit_authorization` so `false` allows a missing resource method is out (see KTD3).
- The page-request `NoMethodError` for a missing policy method stays with AVO-1862.
- `avo/app/controllers/avo/base_controller.rb` reads `inverse_of.name` for `has_one :through` creates. No report hits it, so it stays as is.

### Deferred to Follow-Up Work

- Replying to the customer once the PRs ship, and attaching their write-ups to AVO-2089 when they arrive.

---

## Planning Contract

### Key Technical Decisions

- KTD1. The `has_one` Create link names the child's association back to the parent as `inverse_of`, else the child's `belongs_to` whose foreign key (and foreign type, for `as:`) matches the `has_one`, else nothing. The fallback applies only when the `has_one` sets no `primary_key:`, because create writes the parent's `id` into the foreign key (`app/controllers/avo/base_controller.rb` `create`), which would link a custom-key child to the wrong parent. The create path already accepts a `belongs_to` reflection with a matching foreign key (`same_association?` in `app/controllers/avo/base_controller.rb`), so this links the record with no change to create. Leaving `via_relation` out, as the `has_many` link does, would stop the crash but create an orphan.
- KTD2. `get_items` in `lib/avo/resources/base.rb` wraps each root run of standalone fields in a computed panel and card regardless of declared panels. Panels, tabs and sidebars already wrap theirs (`items_with_standalone_fields_wrapped_in_cards` in `lib/avo/concerns/has_items.rb`), Avo 3 wrapped every run (`lib/avo/concerns/has_items.rb` on `3.x`), and the root-only rule from avo-hq/avo#4165 records no reason. A ce-pov check this run backed restoring it.
- KTD3. R4 is a text change. Letting `false` allow a missing resource method would show Delete to everyone in apps on `false` (Avo 3's default, which the 3 to 4 guide offers to keep) whose policy has no `destroy?`.

### Assumptions

- The user accepts KTD2 once they see the screenshots. If they prefer to keep the Avo 4 rule, U2 is dropped from the core PR and U4 becomes an upgrade-guide note instead.
- The user accepts KTD3 (docs only). The recommendation was made in this session and written into AVO-2089 without an explicit yes.
- Doc wording says "With Pundit" for the missing-method refusal, since an Action Policy policy can answer a missing rule with its default rule.

### Sources

- `app/components/avo/fields/has_one_field/show_component.rb` `create_path` (the crash), `app/components/avo/views/resource_index_component.rb` `create_path` (the guarded `has_many` link).
- `app/controllers/avo/base_controller.rb` `create`, `same_association?`, `create_through_authorized?`.
- `gems/avo-authorization/lib/avo/authorization/authorization_service.rb` `authorize`: `NoPolicyError` honors `explicit_authorization`, a missing method falls to the catch-all. Callers that honor the setting probe `has_method?` first: `lib/avo/concerns/checks_assoc_authorization.rb`, `lib/avo/fields/frame_base_field.rb#authorized?`, `app/controllers/avo/associations_controller.rb#authorize_if_defined`, `app/controllers/avo/actions_controller.rb#act_on_association_authorized?`, the `has_one` show component.
- Rails 8.1 `ActiveRecord::Reflection#automatic_inverse_of`: no automatic inverse with a `foreign_key:` option, or when the child's `belongs_to` is not named after the parent class.

---

## Implementation Units

### Avo core PR (avo-hq/avo)

Waits on: nothing.

### U1. `has_one` Create link without an inverse

**Goal:** An empty `has_one` panel renders, and its Create link links the new record to the parent.

**Requirements:** R1, R2

**Dependencies:** none

**Files:**
- `app/components/avo/fields/has_one_field/show_component.rb`
- `spec/dummy/app/models/user.rb` (a `has_one` Rails cannot invert)
- `spec/dummy/app/avo/resources/user.rb` only if the spec cannot declare the field through `with_temporary_items`
- `spec/features/avo/create_has_one_spec.rb`

**Approach:**
1. Resolve `via_relation` per KTD1 inside `create_path`.
2. Add a dummy `has_one` whose inverse is nil because of a `foreign_key:` option, pointing at a model that has a `belongs_to` on that key (for example a second `has_one` from `User` to `Comment` on `user_id`).

**Patterns to follow:** the existing "creates new post" example in `spec/features/avo/create_has_one_spec.rb`.

**Test scenarios:**
- A user with no record on the inverse-less `has_one` opens the show page: it renders and shows the Create link. This fails on `main` with `NoMethodError`.
- Following that link and saving links the new record to the user, and the panel then shows it.

**Verification:** the new examples pass and fail on `main`, and the existing `create_has_one_spec.rb` examples still pass. The spec asserts `inverse_of` is nil for the association so a future dummy change cannot hide the case.

### U2. Root-level loose fields keep their card

**Goal:** Root runs of standalone fields render in a card next to declared panels.

**Requirements:** R3

**Dependencies:** none

**Files:**
- `lib/avo/resources/base.rb`
- `spec/features/avo/resource_root_fields_card_spec.rb` (new; `spec/features` runs in CI)

**Approach:** drop the declared-panel condition around the wrapping in `get_items` (KTD2). Keep the header injection and the existing panel-plus-card shape.

**Patterns to follow:** `with_temporary_items` as in `spec/features/avo/hide_if_blank_spec.rb`.

**Test scenarios:**
- A resource with a root field and a declared `panel` shows the root field inside a card on the show page. This fails on `main`.
- The same holds on the edit page.
- A resource with no declared panel renders as before: one computed card for its root fields.

**Verification:** the scenarios pass, and before and after screenshots show only the added card. No dummy resource has a loose root field next to a root `panel` (`Person`'s panels sit inside `tabs`, so it is already wrapped on `main`), so shoot a temporary layout: a root `field :name, as: :text` after the `panel` block in `spec/dummy/app/avo/resources/movie.rb`, reverted before committing.

**Execution note:** this is a visual change. Take real screenshots of that layout on the show and the edit page, on `main`'s code and with U2, and put all four in the PR body.

### U5a. Core skills

**Goal:** The shipped core skills match R4 and R6.

**Requirements:** R4, R6

**Dependencies:** none

**Files:**
- `lib/avo/skills/avo-troubleshoot/SKILL.md` (the missing-policy entries and "Authorization suddenly denies everything")
- `lib/avo/skills/avo-update/SKILL.md` (the Avo 3 to 4 pointer)

**Approach:** say what `explicit_authorization` covers per R4 and that `false` does not bring back a missing resource method. Add the Avo 2 first-step line per R6.

**Test expectation:** none, text only. `ws audit-skills` must stay clean.

### Docs PR (avo-hq/docs.avohq.io)

Waits on: Avo core PR, merge order only. The docs describe U1 and U2.

A separate PR because the docs site is its own repository and `.claude/rules/documentation.md` requires the docs change to land there through its own PR.

### U3. `explicit_authorization` pages

**Goal:** The authorization pages say what the setting covers.

**Requirements:** R4

**Dependencies:** none

**Files:**
- `docs/4.0/authorization.md` (the intro line, "Handle missing policies", and the warning under it)
- `docs/4.0/authorization-api.md` (the `explicit_authorization` option table)
- `docs/4.0/avo-3-avo-4-upgrade.md` (the agent prompt's warning line and "`explicit_authorization` default changed to `true`")

**Approach:** keep `authorization-api.md`'s `upload_{FIELD_ID}?` line as it is, since it is already right.

**Test expectation:** none, text only. The docs build passes.

### U4. Fields layout and upgrade entry

**Goal:** The docs describe R3.

**Requirements:** R7

**Dependencies:** U2

**Files:**
- `docs/4.0/fields-layout.md` ("How Avo computes panels")
- `docs/4.0/upgrade.md` (an `avo` entry for the release that ships U1 and U2)

**Approach:** drop the declared-panel condition from both places in "How Avo computes panels": the opening clause "As long as you haven't declared a `panel` of your own" and the sentence "Declaring a panel yourself turns the automatic computing off". Add an upgrade entry that names the card as the only visible change. Use the next `avo` patch version and the entry format of the entries above it.

**Test expectation:** none, text only.

### U5. Avo 2 path and `fail`

**Goal:** The guides cover R5 and R6.

**Requirements:** R5, R6

**Dependencies:** none

**Files:**
- `docs/3.0/avo-2-avo-3-upgrade.md` (the action changes)
- `docs/4.0/avo-3-avo-4-upgrade.md` (a "Coming from Avo 2" note near the top, and the frontmatter prompt's setup step)

**Test expectation:** none, text only.

### Workspace PR (avo-hq/workspace)

Waits on: nothing.

A separate PR because the `avo-authorization` skill ships inside that gem, which lives in the workspace repository (`.claude/rules/gem-shipped-skills.md`).

### U5b. `avo-authorization` skill

**Goal:** The gem's skill matches R4.

**Requirements:** R4

**Dependencies:** none

**Files:**
- `gems/avo-authorization/lib/avo/authorization/skills/avo-authorization/SKILL.md`

**Test expectation:** none, text only. `ws audit-skills` must stay clean.

---

## Verification Contract

- Core: `bundle exec rspec spec/features/avo/create_has_one_spec.rb spec/features/avo/resource_root_fields_card_spec.rb` from the core worktree on Ruby 3.3.1, then the components and features groups that render resources, since U2 changes every show and edit page that mixes root fields and panels.
- Each new example is run once against `main`'s code to see it fail.
- Docs: `npx vitepress build docs` in the docs worktree.
- Skills: `ws audit-skills` from the workspace worktree.
- Licensing grep from `.claude/rules/licensing-stays-in-the-gem.md` on the core branch.

---

## Definition of Done

- R1 to R7 hold, each new spec failed before its fix and passes after.
- Three PRs are open, the core PR links the docs and workspace PRs, and the core PR body carries the U2 before and after screenshots.
- No abandoned-attempt code or stray files remain in any of the three diffs.
