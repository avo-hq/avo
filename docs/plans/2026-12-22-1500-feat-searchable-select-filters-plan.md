---
title: "feat: searchable select and multiple select filters"
type: feat
date: 2026-12-22
artifact_contract: ce-unified-plan/v1
product_contract_source: ce-plan-bootstrap
execution: code
issue: avo-hq/avo#692
---

# feat: searchable select and multiple select filters

## Goal Capsule

- **Objective:** a person using an Avo panel finds an option in a long select filter by typing a few letters, even when
  the list has too many rows to load.
- **Means:** an opt-in type-into-the-field control for basic select and multiple select filters (KTD1), with an
  optional search method in the filter class (KTD2).
- **Authority:** the requirements below, then the key technical decisions, then repo rules.
- **Stop conditions:** a settled decision proves unworkable, or filters that did not opt in change behavior.
- **Execution profile:** one PR on avo-hq/avo, plus one docs PR on avo-hq/docs.avohq.io. Merging stays with the user.

## Product Contract

### Summary

`self.searchable = true` turns a select or multiple select filter into one field you type into. A single pick fills the
field, multiple picks become removable tags. Typing narrows the loaded options, or runs the filter's own search when it
defines one.

### Problem Frame

The filters render native selects. An 80-item list has to be scrolled, and a 50,000-row one cannot sensibly be loaded.
The issue has asked for this since 2022.

### Requirements

- R1. `SelectFilter` and `MultipleSelectFilter` accept `self.searchable = true`. The default is `false`, and a filter
  without it renders exactly as before.
- R2. A searchable single filter shows its picked option in the field, and picking applies it immediately. Clearing it
  removes the filter.
- R3. A searchable multiple filter shows its picks as removable tags, and applies them on the "Filter by" button.
- R4. Without a search method, typing narrows the options `options` returned, in the browser. Grouped options keep
  their group labels. Matching is a substring match on the label.
- R5. With a search method, typing asks an endpoint Avo serves, and `options` is not called. An empty query also runs
  the search, so opening the field can offer first suggestions.
- R6. A filter with a search method can supply labels for the applied values. Without a label the raw value shows.
- R7. The endpoint answers only for a filter the resource declares, that is searchable, that defines a search and that
  is visible to the user, and only when the user may open that index. Narrowing the results is the search method's job.
- R8. All of this works on association tables, under the association's own authorization.
- R9. `apply` receives the same value shapes as today: a string, or an array of strings.

### Key Decisions

- **Basic select and multiple select only.** Governs R1. (session-settled: user-directed — chosen over including dynamic filters or multiple select alone: covers the reporter and the commenter)
- **Developers opt in per filter.** Governs R1. (session-settled: user-directed — chosen over automatic for long lists: nothing changes on upgrade)
- **Type into the field, picks as tags.** Governs R2, R3. (session-settled: user-directed — chosen over a search popover or an always-visible list: picked from a sketch)
- **Loaded options plus server search.** Governs R4, R5. (session-settled: user-directed — chosen over loaded only: very large tables cannot be loaded)
- **The search lives in the filter class.** Governs R5, R7. (session-settled: user-directed — chosen over a `fetch_values_from` URL or the resource's search: one file per filter)
- **Raw value when there is no label.** Governs R6. (session-settled: user-approved — chosen over requiring labels: a missing label must not break the page)
- **Index access guards the endpoint.** Governs R7, R8. (session-settled: user-approved — chosen over an open endpoint: options can be private)
- **Single applies at once, multiple waits for the button.** Governs R2, R3. (session-settled: user-approved — chosen over applying each pick: matches today)
- **Free in core.** (session-settled: user-approved — chosen over gating it like searchable associations: basic filters are Community)

### Scope Boundaries

Deferred: dynamic filters and AVO-1855, typo-tolerant matching, Avo 3.

### Acceptance Examples

- AE1. With "812" applied and a label known for it, the page shows "Ana Ruiz". With none, it shows "812". Covers R6.
- AE2. A user whose policy denies the index gets no options from the endpoint. Covers R7.
- AE3. A URL naming a class the resource does not declare gets a 404, and the class is never loaded. Covers R7.

## Planning Contract

### Key Technical Decisions

- KTD1. **Reuse Tagify.** Core already ships it for the tags field, with select mode, styles and templates. One new
  Stimulus controller extends the existing filter base controller, so the URL encoding and the redirect stay shared.
- KTD2. **`search_options(query)` and `selected_options(values)`.** Both return the same id-to-label Hash `options`
  does, so there is one format to learn. Defining `search_options` is what makes a searchable filter server-backed.
- KTD3. **A `filter_options` action on both the resource and association controllers.** Each runs its own existing index
  authorization. Rejected: answering from `index` itself, because avo-audit_logging would record each search as a visit.
- KTD4. **The filter travels as a slug and is matched against the declared filters**, never constantized (repo rule).
- KTD5. **Labels render with the page**, so an applied filter needs no extra request.

### Risks

- Tagify's select mode reports edits as value changes. The controller compares with the applied value before it applies.
- Turbo caches the page with Tagify's markup in it. The controller takes it down before the cache snapshot.
- The dropdown is appended to the body, so the panel's click-outside handler must ignore it.

## Implementation Units

### U1. Filter API and endpoint

- **Goal:** the filter options and the search endpoint. **Requirements:** R1, R4 to R9.
- **Files:** `lib/avo/filters/base_filter.rb`, `lib/avo/filters/select_filter.rb`,
  `lib/avo/filters/multiple_select_filter.rb`, `app/controllers/avo/base_controller.rb`,
  `app/controllers/avo/associations_controller.rb`, `config/routes/dynamic_routes.rb`,
  `spec/requests/avo/searchable_filters_request_spec.rb`
- **Test scenarios:** search results as JSON; undeclared, non-searchable and hidden filters are 404; index denied by
  policy; association index denied by `view_<association>?`; labels and the raw fallback.

### U2. The control

- **Goal:** the type-into field. **Requirements:** R2, R3, R4, R5. **Dependencies:** U1.
- **Files:** `app/views/avo/base/_select_filter.html.erb`, `app/views/avo/base/_multiple_select_filter.html.erb`,
  `app/views/avo/base/_searchable_filter.html.erb`, `app/components/avo/filters_component.html.erb`,
  `app/javascript/js/controllers/searchable_filter_controller.js`,
  `app/javascript/js/controllers/fields/tags_field_helpers.js`, `app/assets/stylesheets/css/components/filters.css`,
  `spec/system/avo/group_2/filters/searchable_filters_spec.rb`, dummy filters
- **Test scenarios:** type and pick on a single filter; clear it; pick two and remove one on a multiple filter, with the
  panel staying open; server search with the label after reload; group labels.

### U3. Docs and skill

- **Goal:** people and agents can find the option. **Requirements:** R1, R5, R6.
- **Files:** `lib/avo/skills/avo-filters/SKILL.md`, generator templates; in the docs clone
  `docs/4.0/basic-filters.md` and `docs/4.0/basic-filters-api.md`.
- **Verification:** the docs site builds, and the skill audit passes.

## Verification Contract

- The new request and system specs, plus every existing filter spec, pass.
- `standardrb`, `erb_lint` and `eslint` pass on the changed files.
- Before and after screenshots of the panel go in the PR.

## Definition of Done

- Every requirement is covered by a passing spec, and a filter without the option renders unchanged markup.
- The core PR and the docs PR are open and linked. No abandoned code is left in the diff.
