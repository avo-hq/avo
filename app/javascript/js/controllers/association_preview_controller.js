import { Controller } from '@hotwired/stimulus'

// Toggles the expanded index preview row for a has_many / habtm count:
// the row holds a Turbo Frame with no `src`, and the first click sets it
// from the field's preview URL so the association is fetched on demand.
// The row and frame live outside this button's subtree (they are the next
// table row), so they are located by id instead of Stimulus targets.
export default class extends Controller {
  static targets = ['button', 'icon']

  static values = {
    url: String,
    frame: String,
  }

  toggle(event) {
    event.preventDefault()

    const row = document.getElementById(`${this.frameValue}_row`)
    const frame = document.getElementById(this.frameValue)

    if (!row) return

    const expanded = this.element.getAttribute('aria-expanded') === 'true'

    this.element.setAttribute('aria-expanded', String(!expanded))
    row.classList.toggle('hidden', expanded)

    if (this.hasIconTarget) {
      this.iconTarget.classList.toggle('rotate-180', !expanded)
    }

    // Setting `src` triggers Turbo to fetch and swap in the frame content.
    // Only fetch once: later toggles reuse what was loaded, and pagination
    // inside the frame reloads it on its own.
    if (!expanded && frame && !frame.getAttribute('src') && this.urlValue) {
      frame.setAttribute('src', this.urlValue)
    }
  }
}
