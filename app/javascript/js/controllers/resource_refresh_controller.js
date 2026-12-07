import { Controller } from '@hotwired/stimulus'
import { Turbo } from '@hotwired/turbo-rails'

const TURBO_STREAM = 'text/vnd.turbo-stream.html'

// A selected row, an open menu, a row picked with the arrow keys, or a row being dragged (avo-record_reordering).
const BUSY_SELECTOR = [
  '[data-item-select-all-target="itemCheckbox"]:checked', 'dialog[open]', ':popover-open', '.is-keyboard-focused',
  '.sortable-chosen',
].join(', ')

const FOCUSABLE_SELECTOR = 'a[href], button, input, select, textarea, [tabindex]'

// What a list hands to the one its reload puts in its place: a wide table's sideways scroll, and which control had
// focus, so a keyboard user isn't sent back to the top of the page.
const handoffs = new Map()

// The server answers a reload the way it answers a search, by replacing this element.
export default class extends Controller {
  static values = { url: String, interval: Number }

  #timer = null

  connect() {
    this.#takeHandoff()
    this.#schedule()
  }

  disconnect() {
    clearTimeout(this.#timer)
    // A tooltip whose trigger goes while it's hovered never gets its mouseleave, so it would stay on screen.
    this.element.querySelectorAll('[has-data-tippy]').forEach((reference) => {
      // eslint-disable-next-line no-underscore-dangle
      reference._tippy?.destroy()
    })
  }

  // Private

  async #refresh() {
    const url = this.urlValue

    if (!this.#shouldWait) {
      try {
        const response = await fetch(url, {
          headers: {
            Accept: TURBO_STREAM,
            // Signed out, the app answers 401 instead of redirecting and remembering this URL for after sign-in.
            'X-Requested-With': 'XMLHttpRequest',
            'X-Search-Request': 'resource-search-controller',
            'X-Index-Refresh': 'true',
          },
        })
        const stream = await response.text()
        const isStream = response.headers.get('Content-Type')?.startsWith(TURBO_STREAM)
        // Asked again, because a search or a morph may have changed the list, or the user started something with it.
        const isCurrent = this.element.isConnected && this.urlValue === url && !this.#shouldWait

        if (response.ok && isStream && isCurrent) {
          this.#leaveHandoff()
          Turbo.renderStreamMessage(stream)
        }
      } catch {
        // A failed reload leaves the list as it is.
      }
    }

    // The replacement schedules its own reload.
    if (this.element.isConnected) this.#schedule()
  }

  #schedule() {
    clearTimeout(this.#timer)
    this.#timer = setTimeout(() => this.#refresh(), this.intervalValue)
  }

  #leaveHandoff() {
    handoffs.set(this.element.id, {
      scrollLeft: this.#scroller?.scrollLeft,
      focusIndex: [...this.element.querySelectorAll(FOCUSABLE_SELECTOR)].indexOf(document.activeElement),
    })
  }

  #takeHandoff() {
    const handoff = handoffs.get(this.element.id)
    if (!handoff) return

    handoffs.delete(this.element.id)
    if (this.#scroller && handoff.scrollLeft !== undefined) this.#scroller.scrollLeft = handoff.scrollLeft
    this.element.querySelectorAll(FOCUSABLE_SELECTOR)[handoff.focusIndex]?.focus({ preventScroll: true })
  }

  get #scroller() {
    return this.element.querySelector('.card__wrapper')
  }

  // Nobody would see the reload, or it would throw away what the user is doing with the list.
  get #shouldWait() {
    const selection = document.getSelection()

    return document.hidden
      || this.element.getClientRects().length === 0
      || this.element.querySelector(BUSY_SELECTOR) !== null
      || (!selection.isCollapsed && this.element.contains(selection.anchorNode))
  }
}
