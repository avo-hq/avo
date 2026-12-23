import { Turbo } from '@hotwired/turbo-rails'

// A save on the Show page loads the page again, then its lazy frames. Until the user does something else, the field
// that saved goes back to where it was in the window each time more of the page arrives.
let savedField = null

let pendingSave = null

const fieldId = (cell) => cell.closest('[data-field-id]').dataset.fieldId

// A field can be on the page more than once, in tabs for example, where only the selected one has a position.
function visibleCopies(id) {
  const cells = document.querySelectorAll(`[data-field-id="${CSS.escape(id)}"] .inline-edit-cell--show`)

  return Array.from(cells).filter((cell) => cell.checkVisibility())
}

function rememberField(cell) {
  const id = fieldId(cell)
  const page = window.location.pathname
  savedField = { id, page, copy: visibleCopies(id).indexOf(cell), top: cell.getBoundingClientRect().top }
  // Holds the page's height, on the one element that outlives the reload. A shorter page would lose the scroll
  // position.
  document.documentElement.style.minHeight = `${document.documentElement.scrollHeight}px`

  const userTookOver = new AbortController()
  const { signal } = userTookOver
  const forget = () => {
    userTookOver.abort()
    savedField = null
    document.documentElement.style.minHeight = ''
  }
  const events = ['wheel', 'touchstart', 'pointerdown', 'keydown']
  events.forEach((name) => window.addEventListener(name, forget, { capture: true, passive: true, signal }))
  window.addEventListener('turbo:visit', ({ detail: { url } }) => {
    if (new URL(url).pathname !== page) forget()
  }, { signal })
}

// What the page being replaced has and the new one would not.
function carryOver(cell) {
  const manualFrame = cell.closest('turbo-frame[data-manual-frame]')

  document.addEventListener('turbo:before-render', ({ detail: { newBody } }) => {
    // The save's message can't wait in the session's flash instead, because a lazy frame that loads at the same moment
    // would use it up. A message that stays until it is closed is the page's own, and comes back with it.
    const messages = document.querySelectorAll('#alerts > [data-alert-dismiss-after-value]')
    newBody.querySelector('#alerts')?.append(...messages)

    if (manualFrame) newBody.querySelector(`#${CSS.escape(manualFrame.id)}`)?.setAttribute('src', manualFrame.src)
  }, { once: true })
}

// Listens on the document, because the editor can be closed, or the page left, before the answer arrives.
export function followSave(cell) {
  const page = window.location.pathname
  pendingSave?.abort()
  pendingSave = new AbortController()

  document.addEventListener('turbo:before-fetch-response', (event) => {
    const { fetchResponse } = event.detail
    if (!fetchResponse.location.searchParams.has('inline_edit[field]') || !fetchResponse.succeeded) return
    if (!fetchResponse.contentType?.startsWith('text/vnd.turbo-stream.html')) return

    pendingSave.abort()
    // Turbo forgets the pages it kept after any other form, but not after one answered with a stream.
    Turbo.cache.clear()

    if (window.location.pathname !== page) {
      // The answer would reload the page the user went to, or take them back to this one.
      event.preventDefault()
      event.stopPropagation()
    } else if (cell.isConnected) {
      rememberField(cell)
      carryOver(cell)
    }
  }, { signal: pendingSave.signal })
}

export function isSavedField(cell) {
  return savedField !== null && savedField.page === window.location.pathname && savedField.id === fieldId(cell)
}

// Waits for the layout, and for Turbo to settle its own scroll and focus.
export function returnToField(cell, { focus = false } = {}) {
  requestAnimationFrame(() => {
    if (!savedField || visibleCopies(savedField.id)[savedField.copy] !== cell) return

    if (focus) cell.querySelector('.inline-edit-cell__trigger').focus({ preventScroll: true })
    window.scrollBy(0, cell.getBoundingClientRect().top - savedField.top)
  })
}
