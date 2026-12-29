import { Controller } from '@hotwired/stimulus'
import Tagify from '@yaireo/tagify'
import URI from 'urijs'

import { escapeHTML, suggestionItemTemplate, tagTemplate } from './fields/tags_field_helpers'
import { installTagifyTopLayerPositioning, tagifyAppendTarget } from '../helpers/tagify_top_layer'
import debouncePromise from '../helpers/debounce_promise'

// Tagify renders every match again on each key, which lags on a long list. Past this many the list says to type.
const MAX_SHOWN = 500

// Puts a type-to-search box in front of a <select>, which stays the form control: every pick lands in it and fires
// its `change`, so whatever submits or listens to the select needs to know nothing about this.
export default class extends Controller {
  static targets = ['select']

  static values = {
    label: String,
    placeholder: String,
    removeLabel: String,
    emptyLabel: String,
    moreLabel: String,
    searchUrl: String,
  }

  searchCount = 0

  fetchChoices = debouncePromise((url) => fetch(url, { headers: { Accept: 'application/json' } }), 300)

  connect() {
    this.build()
    if (this.selectTarget.autofocus) this.focusInput()
    document.addEventListener('turbo:before-cache', this.teardown)
    document.addEventListener('turbo:before-render', this.teardownBeforeMorph)
    document.addEventListener('turbo:morph', this.build)
    // A frame visit that changes the URL caches the page it stays on, which takes the box down for good.
    document.addEventListener('turbo:load', this.build)
  }

  disconnect() {
    document.removeEventListener('turbo:before-cache', this.teardown)
    document.removeEventListener('turbo:before-render', this.teardownBeforeMorph)
    document.removeEventListener('turbo:morph', this.build)
    document.removeEventListener('turbo:load', this.build)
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

  // Only a single select has one: it covers the input, so it takes the focus in its place.
  get pick() {
    return this.multiple ? null : this.tagify.getTagElms()[0]
  }

  build = () => {
    if (this.tagify) return

    this.input = document.createElement('input')
    this.input.className = this.selectTarget.className
    if (!this.clearable) this.input.classList.add('searchable-select--always-picked')
    this.input.placeholder = this.blankOption?.text || this.placeholderValue
    this.input.disabled = this.selectTarget.disabled
    // Tagify reports its picks as JSON in a `change` of its own, which would reach the form's listeners
    this.input.addEventListener('change', (event) => event.stopPropagation())
    this.selectTarget.after(this.input)
    this.selectTarget.hidden = true

    this.initTagify()
    this.labels = [...this.selectTarget.labels]
    this.labels.forEach((label) => label.addEventListener('click', this.focusInput))
    this.observer.observe(this.selectTarget, { childList: true, subtree: true, attributeFilter: ['disabled'] })
  }

  teardown = () => {
    if (!this.tagify) return

    this.observer.disconnect()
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

  rebuild = () => {
    this.teardown()
    this.build()
  }

  // The app may swap the select's options, or disable it
  observer = new MutationObserver(this.rebuild)

  focusInput = () => (this.pick || this.tagify.DOM.input).focus()

  // Tagify replaces the pick it had focused, which leaves the focus on the page
  restoreFocus = () => {
    if (this.tagify && !this.multiple && document.activeElement === document.body) this.focusInput()
  }

  typeOverPick() {
    this.tagify.editTag(this.pick)
    getSelection().selectAllChildren(this.tagify.getTagTextNode(this.pick))
  }

  // Text typed over a pick reaches Tagify as that pick's value with the typed label, and must not pass as the pick.
  allows = ({ value, label }) => (this.tagify?.whitelist ?? []).some((choice) => (
    choice.value === value && (label === undefined || String(choice.label).trim() === String(label).trim())
  ))

  initTagify() {
    const { emptyLabelValue, moreLabelValue } = this

    this.tagify = new Tagify(this.input, {
      mode: this.multiple ? null : 'select',
      whitelist: this.selected,
      enforceWhitelist: true,
      // Tagify also takes a typed label for a whitelisted value, and would pick the label itself.
      validate: this.allows,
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
        // One past what is shown, so the footer can tell a list that was cut from one that fits
        maxItems: MAX_SHOWN + 1,
        searchKeys: ['label'],
        mapValueTo: 'label',
        closeOnSelect: !this.multiple,
        appendTarget: () => tagifyAppendTarget(this.element),
      },
      templates: {
        tag: tagTemplate,
        dropdownItem: suggestionItemTemplate,
        dropdownItemNoMatch: () => `<div class="searchable-select__empty">${escapeHTML(emptyLabelValue)}</div>`,
        dropdownFooter: (matches) => (
          matches.length > MAX_SHOWN ? `<footer class="searchable-select__empty">${escapeHTML(moreLabelValue)}</footer>` : ''
        ),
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
    this.editOnlyAPick()
    this.tagify.addTags(this.selected, true, true)
    // Tagify reports a change 100 ms late, and only against the last value it reported. Without this one, a pick
    // removed before then would leave the box and stay in the select.
    this.tagify.state.lastOriginalValueReported = this.input.value
    // Tagify renders the whole list on every tag it adds, open or not, so it only gets the list now
    this.tagify.whitelist = this.choices
    this.describePick()
    this.tagify.on('change', () => this.updateSelect())
    // An edit that changes nothing reports no change, and still leaves a new pick in the old one's place
    this.tagify.on('edit:updated', () => this.describePick())
    // Text that was typed and not picked is no value, so it does not stay in the box.
    this.tagify.on('blur', () => this.tagify.input.set.call(this.tagify, ''))
    this.tagify.DOM.scope.addEventListener('keydown', this.onKeydown, true)

    if (this.searchUrlValue) {
      this.tagify.on('input', ({ detail }) => this.search(detail.value))
      this.tagify.on('edit:input', ({ detail }) => this.search(detail.data.newValue))
      this.tagify.on('focus', () => { if (document.activeElement !== this.pick) this.search('') })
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

  describePick() {
    if (!this.pick || this.input.disabled) return

    this.pick.tabIndex = 0
    this.pick.setAttribute('role', 'combobox')
    this.pick.setAttribute('aria-expanded', 'false')
    this.pick.setAttribute('aria-label', this.labelValue)
  }

  updateSelect() {
    const picks = this.tagify.value
    const before = this.selected

    if (picks.length === 0 && !this.clearable) {
      this.tagify.addTags(before, true, true)
      this.describePick()
      setTimeout(this.restoreFocus)

      return
    }

    // A pick the server found is not among the select's options yet
    const known = new Set(this.options.map(({ value }) => value))
    picks.filter(({ value }) => !known.has(value))
      .forEach(({ value }) => this.selectTarget.add(new Option(this.labelFor(value), value)))
    this.observer.takeRecords()

    const values = picks.length > 0 || this.multiple ? picks.map(({ value }) => value) : ['']
    this.options.forEach((option) => { option.selected = values.includes(option.value) })
    this.describePick()

    // Tagify also reports a pick that was put back, and that one must not bring the focus here
    if (String(before.map(({ value }) => value)) === String(this.selected.map(({ value }) => value))) return

    setTimeout(this.restoreFocus)
    this.selectTarget.dispatchEvent(new Event('input', { bubbles: true }))
    this.selectTarget.dispatchEvent(new Event('change', { bubbles: true }))
  }

  // Tagify hands a tag's own text back escaped, and the list it was picked from has it as the server sent it.
  labelFor(value) {
    return this.tagify.whitelist.find((choice) => choice.value === value)?.label ?? value
  }

  onKeydown = (event) => {
    const { key, ctrlKey, metaKey } = event

    // The form's save shortcut. Tagify would take the Enter, so the select stands in as the key's target.
    if (key === 'Enter' && (ctrlKey || metaKey)) {
      event.preventDefault()
      event.stopPropagation()
      this.tagify.dropdown.hide()
      // A pick made a moment ago is still on its way to the select
      this.updateSelect()
      const shortcut = new KeyboardEvent('keydown', { key, ctrlKey, metaKey, bubbles: true, cancelable: true })
      this.selectTarget.dispatchEvent(shortcut)

      return
    }

    if (event.target === this.pick) {
      const types = key.length === 1 && key !== ' ' && !ctrlKey && !metaKey && !event.altKey
      if (types || ['Enter', ' ', 'ArrowDown', 'ArrowUp'].includes(key)) {
        // A typed letter goes on to replace the pick's text
        if (!types) event.preventDefault()
        event.stopPropagation()
        this.typeOverPick()
      }

      return
    }

    // Text that matches nothing would get a line break
    if (key === 'Enter') event.preventDefault()
    // Tab moves on, where Tagify would fill in the first option and add it on the next one. Before the results
    // are in there is nothing to pick either, and Tagify would clear what was typed.
    if (key === 'Tab' || (key === 'Enter' && this.tagify.state.isLoading)) event.stopPropagation()
    if (['Enter', 'Escape'].includes(key)) setTimeout(this.restoreFocus)
  }

  async search(query) {
    this.searchCount += 1
    const search = this.searchCount

    this.tagify.whitelist = null
    this.tagify.loading(true).dropdown.hide()
    // Tagify has listed the last results for this key already, and puts that list on the page a moment from now.
    // Its rows answer no click.
    setTimeout(() => { if (this.tagify?.state.isLoading) this.tagify.dropdown.hide() })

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

  // On a click in a single box whose list is closed, Tagify 4.39 edits the pick, and throws when there is none.
  editOnlyAPick() {
    const { events } = this.tagify
    const { onDoubleClickScope } = events.callbacks
    const callbacks = { ...events.callbacks, onDoubleClickScope(event) { if (event.target) onDoubleClickScope.call(this, event) } }

    this.tagify.events = { ...events, callbacks }
  }

  groupSuggestions() {
    const { dropdown } = this.tagify
    const { createListHTML } = dropdown

    dropdown.createListHTML = (suggestions) => {
      const shown = suggestions.slice(0, MAX_SHOWN)
      const groups = [...new Set(shown.map(({ group }) => group))]

      return groups.map((name) => {
        const heading = name ? `<div class="searchable-select__group">${escapeHTML(name)}</div>` : ''

        return heading + createListHTML(shown.filter(({ group }) => group === name))
      }).join('')
    }
  }
}
