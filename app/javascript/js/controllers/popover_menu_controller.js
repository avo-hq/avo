import { Controller } from '@hotwired/stimulus'

// Whether `text` holds the letters of `query` in order, with any others in between: "cretd" finds "Created at".
const holdsLetters = (text, query) => {
  let from = 0

  return [...query].every((letter) => {
    from = text.indexOf(letter, from) + 1

    return from > 0
  })
}

export default class extends Controller {
  static targets = ['searchInput', 'empty']

  static values = { fuzzy: Boolean }

  // Used by both onToggle (auto-focus) and handleKeydown (arrow navigation).
  get focusableItems() {
    return [...this.element.querySelectorAll('a, button')].filter(
      (el) => !el.closest('[hidden]') && el.dataset.disabled !== 'true',
    )
  }

  get searchInput() {
    return this.hasSearchInputTarget ? this.searchInputTarget : null
  }

  get listItems() {
    return [...this.element.querySelectorAll('.dropdown-menu__list a, .dropdown-menu__list button')]
  }

  connect() {
    // Store bound references so the exact same function can be removed in disconnect.
    // Without this, removeEventListener would silently fail and leak listeners.
    this.boundHandleKeydown = this.handleKeydown.bind(this)
    this.boundOnToggle = this.onToggle.bind(this)
    this.element.addEventListener('toggle', this.boundOnToggle)
    this.element.addEventListener('keydown', this.boundHandleKeydown)
    this.element.addEventListener('turbo:frame-load', this.filterLoadedItems)
  }

  disconnect() {
    this.element.removeEventListener('toggle', this.boundOnToggle)
    this.element.removeEventListener('keydown', this.boundHandleKeydown)
    this.element.removeEventListener('turbo:frame-load', this.filterLoadedItems)
  }

  // A lazy frame's items can arrive after the user started typing
  filterLoadedItems = () => {
    if (this.hasSearchInputTarget) this.filter()
  }

  onToggle(event) {
    if (event.newState !== 'open') return

    // Each open starts unfiltered — a leftover query from the last visit would
    // silently hide items.
    if (this.hasSearchInputTarget) this.resetFilter()

    // requestAnimationFrame ensures the popover is fully rendered before we focus.
    // Focusing before the browser paints causes the scroll to jump in some cases.
    requestAnimationFrame(() => {
      // A searchable menu hands focus to its filter input so the user can just type.
      if (this.hasSearchInputTarget) {
        this.searchInputTarget.focus()
        return
      }

      const items = this.focusableItems
      if (items.length === 0) return

      // Focus the active item if present (e.g. current per-page selection),
      // otherwise fall back to the first item.
      const active = items.find((el) => el.classList.contains('dropdown-menu__item--active'))
      ;(active || items[0]).focus()
    })
  }

  // Narrows the rendered items to those whose text matches the query. Items are
  // queried at call time (not cached) so lazily loaded content — e.g. a
  // turbo-frame inside the list — is filterable as soon as it arrives. An item
  // carrying data-filter-text matches on that instead of its full text, so
  // decorations (timestamps, tags) don't count as matches.
  filter() {
    const query = this.searchInputTarget.value.trim().toLowerCase()
    const items = this.listItems
    const textOf = (item) => (item.dataset.filterText ?? item.textContent).replace(/\s+/g, ' ').trim().toLowerCase()

    let matches = items.filter((item) => textOf(item).includes(query))
    // Only when nothing holds the query as typed, so a loose match never sits above or among the exact ones.
    if (matches.length === 0 && this.fuzzyValue) matches = items.filter((item) => holdsLetters(textOf(item), query))

    items.forEach((item) => {
      item.hidden = !matches.includes(item)
      item.toggleAttribute('data-first-result', item === matches[0])
    })

    if (this.hasEmptyTarget) this.emptyTarget.hidden = matches.length > 0 || query === ''
  }

  resetFilter() {
    this.searchInputTarget.value = ''
    this.filter()
  }

  handleKeydown(event) {
    // The keydown listener is always attached, so guard against firing when closed.
    if (!this.element.matches(':popover-open')) return

    switch (event.key) {
      case 'ArrowDown':
      case 'ArrowUp': {
        const items = this.focusableItems
        if (items.length === 0) return

        event.preventDefault()
        let idx = items.indexOf(document.activeElement)
        // The first item is already the marked one while the user types, so Down moves on to the second.
        if (event.target === this.searchInput && this.listItems.includes(items[0])) idx = 0
        if (event.key === 'ArrowDown') items[idx < items.length - 1 ? idx + 1 : 0].focus()
        else items[idx > 0 ? idx - 1 : items.length - 1].focus()
        break
      }
      case 'Enter': {
        // Enter also confirms a word from an input method, which Safari reports only through the keyCode.
        if (event.target !== this.searchInput || event.isComposing || event.keyCode === 229) return

        event.preventDefault()
        this.focusableItems.find((item) => this.listItems.includes(item))?.click()
        break
      }
      case 'Escape':
        // Close on Escape ourselves. Native popover light-dismiss is unreliable
        // here because other document-level keydown handlers (e.g. the index-row
        // navigator) can consume Escape first. stopPropagation keeps them from
        // also reacting; hidePopover restores focus to the trigger.
        event.preventDefault()
        event.stopPropagation()
        // With a non-empty search query the first Escape only clears it; the next closes.
        if (this.hasSearchInputTarget && this.searchInputTarget.value !== '') {
          this.resetFilter()
          this.searchInputTarget.focus()
        } else {
          this.element.hidePopover()
        }
        break
      default:
    }
  }
}
