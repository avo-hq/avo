import { Controller } from '@hotwired/stimulus'
import { Turbo } from '@hotwired/turbo-rails'

// Sits on a field's row on the Show page. The edit form takes the row's place, and a save replaces the row.
export default class extends Controller {
  #frame = null

  #submission = null

  connect() {
    // Turbo keeps a page left mid-edit with the row hidden, and without its form.
    this.element.hidden = false
  }

  disconnect() {
    // The answer to a slow save must not touch the page the user has gone to. The save itself still goes through.
    this.#submission?.stop()
    this.#frame?.remove()
  }

  open({ params }) {
    // One row at a time.
    document.querySelector('.inline-edit-form')?.dispatchEvent(new CustomEvent('inline-edit-row:close'))

    const frame = document.createElement('turbo-frame')
    frame.id = 'inline_edit'
    frame.className = 'inline-edit-form'
    frame.dataset.turboTemporary = ''
    frame.addEventListener('inline-edit-row:close', () => this.#close())
    frame.addEventListener('click', ({ target }) => target.closest('[data-inline-edit-cancel]') && this.#cancel())
    frame.addEventListener('keydown', (event) => this.#cancelOnEscape(event))
    frame.addEventListener('turbo:before-frame-render', () => { this.element.hidden = true })
    frame.addEventListener('turbo:frame-load', () => this.#focusInput())
    frame.addEventListener('turbo:frame-missing', (event) => this.#reload(event))
    frame.addEventListener('turbo:submit-start', (event) => this.#followSave(event))
    frame.src = params.url

    this.#frame = frame
    this.element.after(frame)
  }

  // Private

  #close() {
    this.#frame?.remove()
    this.#frame = null
    this.element.hidden = false
  }

  #cancel() {
    this.#close()
    this.element.querySelector('.inline-edit-cell__trigger').focus()
  }

  #cancelOnEscape(event) {
    if (event.key !== 'Escape' || event.defaultPrevented) return

    event.stopPropagation()
    this.#cancel()
  }

  #followSave({ detail: { formSubmission } }) {
    this.#submission = formSubmission
    // Going back must not show the old value. Turbo doesn't see to it when a save is answered with a stream.
    Turbo.cache.clear()
    Turbo.cache.exemptPageFromCache()
  }

  // Some inputs, like the date picker and tags, hide the one marked `autofocus` behind their own.
  #focusInput() {
    if (!this.#frame || this.#frame.contains(document.activeElement)) return

    const inputs = this.#frame.querySelectorAll('input, select, textarea, [contenteditable]')
    Array.from(inputs).find((input) => input.tabIndex >= 0 && input.checkVisibility())?.focus()
  }

  // The record or the user's access changed since the page loaded, so show it as it is now.
  #reload(event) {
    event.preventDefault()
    Turbo.visit(window.location.href, { action: 'replace' })
  }
}
