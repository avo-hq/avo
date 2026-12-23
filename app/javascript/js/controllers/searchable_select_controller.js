import { Controller } from '@hotwired/stimulus'
import Tagify from '@yaireo/tagify'
import URI from 'urijs'

import { escapeHTML, suggestionItemTemplate, tagTemplate } from './fields/tags_field_helpers'
import { installTagifyTopLayerPositioning, tagifyAppendTarget } from '../helpers/tagify_top_layer'
import debouncePromise from '../helpers/debounce_promise'

// Puts a type-to-search box in front of a <select>, which stays the form control: every pick lands in it and fires
// its `change`, so whatever submits or listens to the select needs to know nothing about this.
export default class extends Controller {
  static targets = ['select']

  static values = {
    label: String,
    placeholder: String,
    removeLabel: String,
    emptyLabel: String,
    searchUrl: String,
  }

  searchCount = 0

  searching = false

  fetchChoices = debouncePromise((url) => fetch(url, { headers: { Accept: 'application/json' } }), 300)

  connect() {
    this.build()
    if (this.selectTarget.autofocus) this.focusInput()
    document.addEventListener('turbo:before-cache', this.teardown)
    document.addEventListener('turbo:before-render', this.teardownBeforeMorph)
    document.addEventListener('turbo:morph', this.build)
  }

  disconnect() {
    document.removeEventListener('turbo:before-cache', this.teardown)
    document.removeEventListener('turbo:before-render', this.teardownBeforeMorph)
    document.removeEventListener('turbo:morph', this.build)
    this.teardown()
  }

  get multiple() {
    return this.selectTarget.multiple
  }

  get options() {
    return [...this.selectTarget.options]
  }

  get blankOption() {
    return this.options.find(({ value }) => value === '')
  }

  // Like the select itself, a single one without a blank option always holds a value
  get clearable() {
    return this.multiple || Boolean(this.blankOption)
  }

  get choices() {
    return this.options.filter((option) => option.value !== '' && !option.disabled).map(this.toChoice)
  }

  get selected() {
    return [...this.selectTarget.selectedOptions].filter(({ value }) => value !== '').map(this.toChoice)
  }

  toChoice = (option) => ({
    value: option.value,
    label: option.text,
    group: option.closest('optgroup')?.label,
  })

  build = () => {
    if (this.tagify) return

    this.input = document.createElement('input')
    this.input.className = this.selectTarget.className
    if (!this.clearable) this.input.classList.add('searchable-select--always-picked')
    this.input.placeholder = this.blankOption?.text || this.placeholderValue
    this.input.disabled = this.selectTarget.disabled
    this.selectTarget.after(this.input)
    this.selectTarget.hidden = true

    this.initTagify()
    this.labels = [...this.selectTarget.labels]
    this.labels.forEach((label) => label.addEventListener('click', this.focusInput))
  }

  teardown = () => {
    if (!this.tagify) return

    this.labels.forEach((label) => label.removeEventListener('click', this.focusInput))
    this.tagify.destroy()
    this.tagify = null
    this.input.remove()
    this.selectTarget.hidden = false
  }

  // The server renders a plain select, and a morph would tear the box out from under Tagify.
  teardownBeforeMorph = ({ detail }) => {
    if (detail.renderMethod === 'morph') this.teardown()
  }

  focusInput = () => this.tagify.DOM.input.focus()

  initTagify() {
    const { emptyLabelValue } = this

    this.tagify = new Tagify(this.input, {
      mode: this.multiple ? null : 'select',
      whitelist: this.choices,
      enforceWhitelist: true,
      // Tagify also takes a typed label for a whitelisted value, and would pick the label itself.
      validate: ({ value }) => (this.tagify?.whitelist ?? []).some((choice) => choice.value === value),
      skipInvalid: true,
      removeLabel: this.removeLabelValue,
      addTagOnBlur: false,
      // Clicking the pick of a single select types over it. Text that matches nothing puts the pick back.
      editTags: this.multiple ? false : { clicks: 1, keepInvalid: false },
      pasteAsTags: false,
      // A label may hold any character, so nothing typed splits it: this pattern never matches.
      delimiters: '(?!)',
      tagTextProp: 'label',
      dropdown: {
        enabled: 0,
        maxItems: Infinity,
        searchKeys: ['label'],
        mapValueTo: 'label',
        closeOnSelect: !this.multiple,
        appendTarget: () => tagifyAppendTarget(this.element),
      },
      templates: {
        tag: tagTemplate,
        dropdownItem: suggestionItemTemplate,
        dropdownItemNoMatch: () => `<div class="searchable-select__empty">${escapeHTML(emptyLabelValue)}</div>`,
      },
    })
    installTagifyTopLayerPositioning(this.tagify)

    // Tagify ignores case here, but `US` and `us` are two values
    this.tagify.isTagDuplicate = (value, _caseSensitive, tagId) => (
      // eslint-disable-next-line no-underscore-dangle
      this.tagify.value.some((tag) => tag.value === String(value) && tag.__tagId !== tagId)
    )

    this.describeInput()
    this.groupSuggestions()
    this.tagify.addTags(this.selected, true, true)
    this.tagify.on('change', () => this.updateSelect())

    if (this.searchUrlValue) {
      this.tagify.on('input', ({ detail }) => this.search(detail.value))
      this.tagify.on('edit:input', ({ detail }) => this.search(detail.data.newValue))
      this.tagify.on('focus', () => this.search(''))
      this.tagify.DOM.scope.addEventListener('keydown', this.holdEnter, true)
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

  updateSelect() {
    const picks = this.tagify.value
    const before = this.selected

    if (picks.length === 0 && !this.clearable) {
      this.tagify.addTags(before, true, true)

      return
    }

    // A pick the server found is not among the select's options yet
    picks.filter(({ value }) => !this.options.some((option) => option.value === value))
      .forEach(({ value }) => this.selectTarget.add(new Option(this.labelFor(value), value)))

    const values = picks.length > 0 || this.multiple ? picks.map(({ value }) => value) : ['']
    this.options.forEach((option) => { option.selected = values.includes(option.value) })

    if (String(before.map(({ value }) => value)) === String(this.selected.map(({ value }) => value))) return

    this.selectTarget.dispatchEvent(new Event('input', { bubbles: true }))
    this.selectTarget.dispatchEvent(new Event('change', { bubbles: true }))
  }

  // Tagify hands a tag's own text back escaped, and the list it was picked from has it as the server sent it.
  labelFor(value) {
    return this.tagify.whitelist.find((choice) => choice.value === value)?.label ?? value
  }

  // Before the results are in, Enter has nothing to pick, and Tagify would clear what was typed.
  holdEnter = (event) => {
    if (event.key !== 'Enter' || !this.searching) return

    event.preventDefault()
    event.stopPropagation()
  }

  async search(query) {
    this.searching = true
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

    // The user kept typing
    if (search !== this.searchCount) return

    this.searching = false
    // The user left the field or the page
    if (!this.tagify || !this.element.contains(document.activeElement)) return

    this.tagify.whitelist = choices
    // The server did the matching, maybe on something other than the label, so every result shows. Tagify only
    // reports a search without results when it is given the query.
    this.tagify.loading(false).dropdown.show(choices.length > 0 ? '' : query)
  }

  groupSuggestions() {
    const { dropdown } = this.tagify
    const { createListHTML } = dropdown

    dropdown.createListHTML = (suggestions) => {
      const groups = [...new Set(suggestions.map(({ group }) => group))]

      return groups.map((name) => {
        const heading = name ? `<div class="searchable-select__group">${escapeHTML(name)}</div>` : ''

        return heading + createListHTML(suggestions.filter(({ group }) => group === name))
      }).join('')
    }
  }
}
