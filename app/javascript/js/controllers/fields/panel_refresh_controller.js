import { Controller } from '@hotwired/stimulus'

export default class extends Controller {
  refresh() {
    const frame = this.context.scope.element.closest('turbo-frame')
    const icon = this.element.querySelector('svg')
    icon.classList.add('animate-spin')
    if (frame) {
      // Settles when the request ends, even one that failed and left the old list in place.
      frame.reload().then(() => {
        icon.classList.remove('animate-spin')
      })
    } else {
      console.error(
        `Element with ID '${this.turboFrameIdValue}' not found.`,
      )
    }
  }
}
