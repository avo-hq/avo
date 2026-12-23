import { Controller } from '@hotwired/stimulus'
import { Turbo } from '@hotwired/turbo-rails'
import { focusFirstInput, reloadPage } from '../helpers/inline_edit'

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
    document.querySelectorAll('.inline-edit-form').forEach((form) => form.dispatchEvent(new CustomEvent('inline-edit-row:close')))
    if (document.querySelector('.inline-edit-form')) return

    const frame = document.createElement('turbo-frame')
    frame.id = 'inline_edit'
    frame.className = `inline-edit-form ${params.width ?? 'w-full'}`
    frame.dataset.turboTemporary = ''
    frame.addEventListener('inline-edit-row:close', () => this.#close())
    frame.addEventListener('click', ({ target }) => target.closest('[data-inline-edit-cancel]') && this.#cancel())
    frame.addEventListener('keydown', (event) => this.#cancelOnEscape(event))
    frame.addEventListener('turbo:before-frame-render', () => { this.element.hidden = true })
    frame.addEventListener('turbo:frame-load', () => focusFirstInput(frame))
    frame.addEventListener('turbo:frame-missing', reloadPage)
    frame.addEventListener('turbo:submit-start', (event) => this.#followSave(event))
    frame.addEventListener('turbo:submit-end', () => { this.#submission = null })
    frame.src = params.url

    this.#frame = frame
    this.element.after(frame)
  }

  // Private

  // Stays open while a save runs, or a refused one would go unnoticed.
  #close() {
    if (this.#submission) return

    this.#frame?.remove()
    this.#frame = null
    this.element.hidden = false
  }

  #cancel() {
    this.#close()
    if (!this.element.hidden) this.element.querySelector('.inline-edit-cell__trigger').focus()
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
}
