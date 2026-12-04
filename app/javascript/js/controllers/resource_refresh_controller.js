import { Controller } from '@hotwired/stimulus'
import { Turbo } from '@hotwired/turbo-rails'

// How far a wide table was scrolled sideways, handed from a list to the one its reload puts in its place.
const scrollPositions = new Map()

// Reloads an index's records for resources that set `index_refresh_every`. The server answers the way it answers
// a search, by replacing this element, and a reload still on its way when the element goes is dropped.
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
    this.element.querySelectorAll('[has-data-tippy]').forEach((element) => element._tippy?.hide())
  }

  // Private

  async #refresh() {
    if (!this.#shouldWait) {
      this.#abortController = new AbortController()

      try {
        const response = await fetch(this.urlValue, {
          headers: {
            Accept: 'text/vnd.turbo-stream.html',
            'X-Search-Request': 'resource-search-controller',
            'X-Index-Refresh': 'true',
          },
          signal: this.#abortController.signal,
        })
        const stream = await response.text()

        // Asked again, because the user may have started something while the reload was on its way.
        if (response.ok && response.headers.get('Content-Type')?.startsWith('text/vnd.turbo-stream.html') && !this.#shouldWait) {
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

  // Nobody would see the reload, or it would throw away what the user is doing with the list: selected rows, an
  // open menu, the keyboard moving through it. Text fields match :focus-visible however they were focused.
  get #shouldWait() {
    return document.hidden
      || this.element.getClientRects().length === 0
      || this.#hasSelectedRecords
      || this.element.querySelector('dialog[open], :popover-open, :focus-visible') !== null
  }

  get #hasSelectedRecords() {
    return [...this.element.querySelectorAll('[data-selected-resources]')].some((element) => {
      try {
        return JSON.parse(element.dataset.selectedResources).length > 0
      } catch {
        return false
      }
    })
  }
}
