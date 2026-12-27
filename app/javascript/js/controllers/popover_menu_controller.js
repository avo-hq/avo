import { Controller } from '@hotwired/stimulus'

// Whether `text` holds the letters of `query` in order, with any others in between: "cretd" finds "Created at".
const holdsLetters = (text, query) => {
  let from = 0

  return [...query].every((letter) => {
    from = text.indexOf(letter, from) + 1

    return from > 0
  })
}

// Text as people type it: no case, no accents, single spaces. "romana" finds "Română". Only the Latin, Greek and
// Cyrillic accents go: in Japanese, Hindi or Thai a combining mark makes another letter, so another word.
const fold = (text) => text
  .normalize('NFD')
  .replace(/[\u0300-\u036f]/g, '')
  .normalize('NFC')
  .replace(/\s+/g, ' ')
  .trim()
  .toLowerCase()

export default class extends Controller {
  static targets = ['searchInput', 'empty']

  static values = { fuzzy: Boolean }

  // Used by both onToggle (auto-focus) and handleKeydown (arrow navigation).
  get focusableItems() {
    return [...this.element.querySelectorAll('a, button')].filter(
      (el) => !el.closest('[hidden]') && el.dataset.disabled !== 'true',
    )
  }

  // The row Enter picks, as `filter` marked it
  get firstResult() {
    return this.element.querySelector('[data-first-result]')
  }

  connect() {
    // Store bound references so the exact same function can be removed in disconnect.
    // Without this, removeEventListener would silently fail and leak listeners.
    this.boundHandleKeydown = this.handleKeydown.bind(this)
    this.boundOnToggle = this.onToggle.bind(this)
    this.element.addEventListener('toggle', this.boundOnToggle)
    this.element.addEventListener('keydown', this.boundHandleKeydown)
  }

  disconnect() {
    this.element.removeEventListener('toggle', this.boundOnToggle)
    this.element.removeEventListener('keydown', this.boundHandleKeydown)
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
  // turbo-frame inside the list — is filterable as soon as it arrives, which
  // may be after the user started typing, so its load filters again. An item
  // carrying data-filter-text matches on that instead of its full text, so
  // decorations (timestamps, tags) don't count as matches.
  filter(event) {
    const query = fold(this.searchInputTarget.value)
    const items = [...this.element.querySelectorAll('.dropdown-menu__list a, .dropdown-menu__list button')]
    const textOf = (item) => fold(item.dataset.filterText ?? item.textContent)

    let matches = items.filter((item) => textOf(item).includes(query))
    // Only when nothing holds the query as typed, so a loose match never sits above or among the exact ones.
    if (matches.length === 0 && this.fuzzyValue) matches = items.filter((item) => holdsLetters(textOf(item), query))

    items.forEach((item) => { item.hidden = !matches.includes(item) })
    const first = this.focusableItems.find((item) => matches.includes(item))
    items.forEach((item) => item.toggleAttribute('data-first-result', item === first))
    if (event?.type === 'input') first?.scrollIntoView({ block: 'nearest' })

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
        // The first result is already the marked one while the user types, so Down moves on to the second, if any.
        const marked = items[0] === this.firstResult && items[1]?.closest('.dropdown-menu__list')
        if (this.searchInputTargets.includes(event.target) && marked) idx = 0
        if (event.key === 'ArrowDown') items[idx < items.length - 1 ? idx + 1 : 0].focus()
        else items[idx > 0 ? idx - 1 : items.length - 1].focus()
        break
      }
      case 'Enter': {
        // Enter also confirms a word from an input method, which Safari reports only through the keyCode.
        if (!this.searchInputTargets.includes(event.target) || event.isComposing || event.keyCode === 229) return

        event.preventDefault()
        // Holding down the Enter that opened the menu picks nothing
        if (!event.repeat) this.firstResult?.click()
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
