import { Controller } from '@hotwired/stimulus'

export default class extends Controller {
  refresh() {
    const frame = this.context.scope.element.closest('turbo-frame')
    // The tabler refresh icon's arrows point counterclockwise, so the spin must run in reverse to match.
    const icon = this.element.querySelector('svg')
    icon.classList.add('animate-spin', '[animation-direction:reverse]')
    if (frame) {
      frame.classList.add('opacity-50')
      // Settles when the request ends, even one that failed and left the old list in place.
      frame.reload().then(() => {
        frame.classList.remove('opacity-50')
        icon.classList.remove('animate-spin', '[animation-direction:reverse]')
      })
    } else {
      console.error(
        `Element with ID '${this.turboFrameIdValue}' not found.`,
      )
    }
  }
}
