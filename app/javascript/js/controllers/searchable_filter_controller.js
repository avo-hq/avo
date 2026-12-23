import Tagify from '@yaireo/tagify'
import URI from 'urijs'

import { escapeHTML, suggestionItemTemplate, tagTemplate } from './fields/tags_field_helpers'
import BaseFilterController from './filter_controller'
import debouncePromise from '../helpers/debounce_promise'

// The select filters' type-to-search control. A single select applies each pick, a multiple one waits for its button.
export default class extends BaseFilterController {
  static targets = ['input', 'urlRedirect']

  static values = {
    filterClass: String,
    label: String,
    removeLabel: String,
    emptyLabel: String,
    multiple: Boolean,
    choices: Array,
    selected: Array,
    searchUrl: String,
  }

  searchCount = 0

  fetchChoices = debouncePromise((url) => fetch(url, { headers: { Accept: 'application/json' } }), 300)

  connect() {
    this.initTagify()
    document.addEventListener('turbo:before-cache', this.destroyTagify)
  }

  disconnect() {
    document.removeEventListener('turbo:before-cache', this.destroyTagify)
    this.destroyTagify()
  }

  getFilterValue() {
    const values = this.tagify.value.map(({ value }) => value)

    if (values.length === 0) return null

    return this.multipleValue ? values : values[0]
  }

  getFilterClass() {
    return this.filterClassValue
  }

  initTagify() {
    const { emptyLabelValue } = this

    this.tagify = new Tagify(this.inputTarget, {
      mode: this.multipleValue ? null : 'select',
      whitelist: this.withSelected(this.choicesValue),
      enforceWhitelist: true,
      // Tagify also takes a typed label for a whitelisted value, and would apply the label itself.
      validate: ({ value }) => (this.tagify?.whitelist ?? []).some((choice) => choice.value === value),
      skipInvalid: true,
      removeLabel: this.removeLabelValue,
      addTagOnBlur: false,
      // Clicking the pick of a single select types over it. Text that matches nothing puts the pick back.
      editTags: this.multipleValue ? false : { clicks: 1, keepInvalid: false },
      pasteAsTags: false,
      // A label may hold any character, so nothing typed splits it: this pattern never matches.
      delimiters: '(?!)',
      tagTextProp: 'label',
      dropdown: {
        enabled: 0,
        maxItems: Infinity,
        searchKeys: ['label'],
        mapValueTo: 'label',
        closeOnSelect: !this.multipleValue,
      },
      templates: {
        tag: tagTemplate,
        dropdownItem: suggestionItemTemplate,
        dropdownItemNoMatch: () => `<div class="filters-search__empty">${escapeHTML(emptyLabelValue)}</div>`,
      },
    })

    // Tagify ignores case here, but `US` and `us` are two values
    this.tagify.isTagDuplicate = (value, _caseSensitive, tagId) => (
      // eslint-disable-next-line no-underscore-dangle
      this.tagify.value.some((tag) => tag.value === String(value) && tag.__tagId !== tagId)
    )

    this.describeInput()
    this.groupSuggestions()
    this.tagify.addTags(this.selectedValue, true, true)

    if (!this.multipleValue) this.tagify.on('change', () => this.applyPick())

    if (this.searchUrlValue) {
      this.tagify.on('input', ({ detail }) => this.search(detail.value))
      this.tagify.on('edit:input', ({ detail }) => this.search(detail.data.newValue))
      this.tagify.on('focus', () => this.search(''))
      // Tagify fills the input on a paste, or the pick typed over, without reporting it as input
      this.tagify.DOM.scope.addEventListener('paste', ({ target }) => setTimeout(() => this.search(target.textContent)))
    }
  }

  describeInput() {
    const { input } = this.tagify.DOM

    input.setAttribute('aria-label', this.labelValue)
    input.setAttribute('role', 'combobox')
    input.setAttribute('aria-expanded', 'false')
    this.tagify.on('dropdown:show', () => input.setAttribute('aria-expanded', 'true'))
    this.tagify.on('dropdown:hide', () => input.setAttribute('aria-expanded', 'false'))
  }

  destroyTagify = () => {
    this.tagify?.destroy()
    this.tagify = null
    // Tagify keeps its picks in the input, and would read them back over the applied ones when the user returns.
    this.inputTarget.value = ''
  }

  applyPick() {
    const applied = this.selectedValue[0]?.value ?? null

    if (this.getFilterValue() !== applied) this.changeFilter()
  }

  async search(query) {
    this.searchCount += 1
    const search = this.searchCount

    this.tagify.whitelist = null
    this.tagify.loading(true).dropdown.hide()

    let choices = []
    try {
      const response = await this.fetchChoices(new URI(this.searchUrlValue).setSearch('q', query).toString())
      if (response.ok) choices = await response.json()
    } catch {
      // Offline: the empty list says nothing was found, and the next keystroke tries again.
    }

    // The user kept typing, or left the field or the page
    if (search !== this.searchCount || !this.tagify || !this.element.contains(document.activeElement)) return

    this.tagify.whitelist = choices
    // The server did the matching, maybe on something other than the label, so every result shows. Tagify only
    // reports a search without results when it is given the query.
    this.tagify.loading(false).dropdown.show(choices.length > 0 ? '' : query)
  }

  // Tagify only accepts whitelisted values, and an applied value need not be among the loaded choices.
  withSelected(choices) {
    const known = new Set(choices.map(({ value }) => value))

    return [...choices, ...this.selectedValue.filter(({ value }) => !known.has(value))]
  }

  groupSuggestions() {
    const { dropdown } = this.tagify
    const { createListHTML } = dropdown

    dropdown.createListHTML = (suggestions) => {
      const groups = [...new Set(suggestions.map(({ group }) => group))]

      return groups.map((name) => {
        const heading = name ? `<div class="filters-search__group">${escapeHTML(name)}</div>` : ''

        return heading + createListHTML(suggestions.filter(({ group }) => group === name))
      }).join('')
    }
  }
}
