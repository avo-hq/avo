import { Controller } from '@hotwired/stimulus'
import { Turbo } from '@hotwired/turbo-rails'
import { hideAll } from 'tippy.js'

const TURBO_STREAM = 'text/vnd.turbo-stream.html'

// A selected row, an open menu, or the keyboard moving through the list.
const BUSY_SELECTOR = [
  '[data-item-select-all-target="itemCheckbox"]:checked', 'dialog[open]', ':popover-open', ':focus-visible',
].join(', ')

// How far a wide table was scrolled sideways, handed from a list to the one its reload puts in its place.
const scrollPositions = new Map()

// The server answers a reload the way it answers a search, by replacing this element. A reload still on its way
// when the element goes is dropped, or it would put back an older list.
export default class extends Controller {
  static values = { url: String, interval: Number }

  #timer = null

  #abortController = null

  connect() {
    this.#restoreScroll()
    this.#schedule()
  }

  disconnect() {
    clearTimeout(this.#timer)
    this.#abortController?.abort()
    // A tooltip whose trigger goes while it's hovered never gets its mouseleave, so it would stay on screen.
    hideAll({ duration: 0 })
  }

  // Private

  async #refresh() {
    if (!this.#shouldWait) {
      this.#abortController = new AbortController()

      try {
        const response = await fetch(this.urlValue, {
          headers: {
            Accept: TURBO_STREAM,
            'X-Search-Request': 'resource-search-controller',
            'X-Index-Refresh': 'true',
          },
          signal: this.#abortController.signal,
        })
        const stream = await response.text()
        const isStream = response.headers.get('Content-Type')?.startsWith(TURBO_STREAM)

        // Asked again, because the user may have started something while the reload was on its way.
        if (response.ok && isStream && !this.#shouldWait) {
          scrollPositions.set(this.element.id, this.#scrollers.map((scroller) => scroller.scrollLeft))
          Turbo.renderStreamMessage(stream)
        }
      } catch {
        // A failed or dropped reload leaves the list as it is.
      }
    }

    // The replacement schedules its own reload, and this one is cleared when this element goes.
    if (this.element.isConnected) this.#schedule()
  }

  #schedule() {
    clearTimeout(this.#timer)
    this.#timer = setTimeout(() => this.#refresh(), this.intervalValue)
  }

  #restoreScroll() {
    const positions = scrollPositions.get(this.element.id) ?? []
    scrollPositions.delete(this.element.id)

    this.#scrollers.forEach((scroller, index) => {
      if (positions[index] !== undefined) scroller.scrollLeft = positions[index]
    })
  }

  get #scrollers() {
    return [...this.element.querySelectorAll('.card__wrapper')]
  }

  // Nobody would see the reload, or it would throw away what the user is doing with the list. Text fields match
  // :focus-visible however they were focused.
  get #shouldWait() {
    return document.hidden
      || this.element.getClientRects().length === 0
      || this.element.querySelector(BUSY_SELECTOR) !== null
  }
}
