import { Turbo } from '@hotwired/turbo-rails'

// Some inputs, like the date picker and tags, hide the one marked `autofocus` behind their own.
export function focusFirstInput(container) {
  if (!container || container.contains(document.activeElement)) return

  const inputs = container.querySelectorAll('input, select, textarea, [contenteditable]')
  Array.from(inputs).find((input) => input.tabIndex >= 0 && input.checkVisibility())?.focus()
}

// The record or the user's access changed since the page loaded, so show it as it is now.
export function reloadPage(event) {
  event.preventDefault()
  Turbo.visit(window.location.href, { action: 'replace' })
}
