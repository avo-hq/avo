import { Controller } from '@hotwired/stimulus'
import { useClickOutside } from 'stimulus-use'

export default class extends Controller {
  static targets = ['menu']

  static values = {
    // One may want to have elements that are exempt from triggering the click outside event
    exemptionContainers: Array,
    logger: Boolean,
    // Opt-in: open the panel start-aligned when it fits, end-aligned when it
    // would run past the viewport's end edge, so it is never clipped.
    flip: Boolean,
  }

  get exemptionContainerTargets() {
    return this.exemptionContainersValue.map((selector) => document.querySelector(selector)).filter(Boolean)
  }

  get isOpen() {
    return this.menuTarget.hasAttribute('open')
  }

  get focusableItems() {
    return [...this.menuTarget.querySelectorAll('a, button')].filter(
      (el) => !el.closest('[hidden]') && el.dataset.disabled !== 'true',
    )
  }

  clickOutside(e) {
    // Picking a suggestion, or removing a tag, takes the clicked element off the page before the click gets here
    if (!e.target.isConnected) return

    if (this.hasMenuTarget) {
      const isInExemptionContainer = this.hasExemptionContainersValue && this.exemptionContainerTargets.some((container) => container.contains(e.target))

      if (!isInExemptionContainer && this.isOpen) {
        this.close()
      }
    }
  }

  connect() {
    useClickOutside(this)
    this.boundHandleKeydown = this.handleKeydown.bind(this)
    if (this.hasMenuTarget && this.isOpen) this.maybeFlip()
  }

  disconnect() {
    this.element.removeEventListener('keydown', this.boundHandleKeydown)
  }

  toggle() {
    if (this.isOpen) {
      this.close()
    } else {
      this.open()
    }
  }

  open() {
    this.menuTarget.show()
    this.maybeFlip()
    this.element.addEventListener('keydown', this.boundHandleKeydown)
    document.body.classList.add('dropdown-open')
    this.dispatch('open', { bubbles: true })
    this.focusedOnOpen = null
    requestAnimationFrame(() => this.focusActiveItem())
  }

  // Also the action of a lazy frame in the menu: its items arrive after the menu opened. Focus the user moved
  // since then stays where they put it.
  focusActiveItem() {
    if (!this.isOpen) return
    if (this.focusedOnOpen && document.activeElement !== this.focusedOnOpen) return

    const items = this.focusableItems
    if (items.length === 0) {
      this.focusedOnOpen = document.activeElement
      return
    }

    const activeItem = items.find((el) =>
      [...el.classList].some((cls) => cls.endsWith('--active')) || el.getAttribute('aria-selected') === 'true',
    )
    this.focusedOnOpen = activeItem || items[0]
    this.focusedOnOpen.focus()
  }

  close() {
    this.menuTarget.close()
    this.element.removeEventListener('keydown', this.boundHandleKeydown)
    document.body.classList.remove('dropdown-open')
  }

  // Re-align the panel when `flip` is enabled. Measure from the start-aligned
  // position first, then switch to end-aligned only if the panel would spill
  // past the viewport edge on the end side (right in LTR, left in RTL), so it
  // opens toward the free space instead of being clipped. The two modifiers are
  // defined in components/ui/dropdown.css. Dropdowns that don't opt in are
  // untouched. One that fits neither way stays start-aligned, where the page can
  // still scroll to the rest of it.
  maybeFlip() {
    if (!this.flipValue || !this.hasMenuTarget) return

    const panel = this.menuTarget
    panel.classList.remove('dropdown-popover--end')
    panel.classList.add('dropdown-popover--start')

    const rtl = getComputedStyle(panel).direction === 'rtl'
    const pastLeft = () => panel.getBoundingClientRect().left < 0
    const pastRight = () => panel.getBoundingClientRect().right > document.documentElement.clientWidth
    const align = (from, to) => { panel.classList.replace(`dropdown-popover--${from}`, `dropdown-popover--${to}`) }

    if (rtl ? pastLeft() : pastRight()) {
      align('start', 'end')
      if (rtl ? pastRight() : pastLeft()) align('end', 'start')
    }
  }

  handleKeydown(event) {
    // Tagify's box walks its own suggestions with the arrows
    if (event.target.isContentEditable && event.key.startsWith('Arrow')) return

    const items = this.focusableItems
    if (items.length === 0) return

    const currentIndex = items.indexOf(document.activeElement)

    switch (event.key) {
      case 'ArrowDown':
        event.preventDefault()
        items[currentIndex < items.length - 1 ? currentIndex + 1 : 0].focus()
        break
      case 'ArrowUp':
        event.preventDefault()
        items[currentIndex > 0 ? currentIndex - 1 : items.length - 1].focus()
        break
      case 'Escape':
        event.preventDefault()
        this.close()
        break
      default:
    }
  }
}
