import { Controller } from '@hotwired/stimulus'
import { Turbo } from '@hotwired/turbo-rails'
import { followSave, isSavedField, returnToField } from '../helpers/inline_edit_show_reload'

const VIEWPORT_MARGIN = 8

// Sits on a table row, or on a Show field's value. The form it opens lives in the cell, so replacing the row after a
// save closes it too.
export default class extends Controller {
  static values = { columns: Array }

  #panel = null

  #trigger = null

  connect() {
    if (!this.#onShow || !isSavedField(this.element)) return

    returnToField(this.element, { focus: true })
    window.addEventListener('turbo:frame-load', this.#stayInPlace)
  }

  disconnect() {
    window.removeEventListener('turbo:frame-load', this.#stayInPlace)
    this.#remove()
  }

  open({ currentTarget, params }) {
    // One cell at a time, whichever row holds it.
    document.querySelector('.inline-edit')?.dispatchEvent(new CustomEvent('inline-edit:close'))

    this.#trigger = currentTarget
    this.#panel = document.createElement('div')
    this.#panel.className = 'inline-edit'
    this.#panel.dataset.turboTemporary = ''
    this.#panel.addEventListener('inline-edit:close', () => this.#remove())
    this.#panel.addEventListener('keydown', (event) => this.#closeOnEscape(event))
    if (this.#onShow) {
      this.#panel.addEventListener('turbo:submit-start', () => followSave(this.element))
    } else {
      this.#panel.addEventListener('turbo:before-fetch-response', (event) => this.#releaseRow(event))
    }
    this.#panel.addEventListener('turbo:frame-load', () => this.#focusInput())
    this.#panel.addEventListener('turbo:frame-missing', (event) => this.#reload(event))

    const frame = document.createElement('turbo-frame')
    frame.id = 'inline_edit'
    frame.src = this.#url(params.url)
    this.#panel.append(frame)

    currentTarget.closest('.inline-edit-cell').append(this.#panel)
    this.#place()

    this.resizeObserver = new ResizeObserver(this.#place)
    this.resizeObserver.observe(this.#panel)
    window.addEventListener('resize', this.#place)
    window.addEventListener('scroll', this.#place, true)
  }

  close() {
    this.#remove()
    this.#trigger?.focus()
  }

  // Private

  #remove() {
    this.resizeObserver?.disconnect()
    window.removeEventListener('resize', this.#place)
    window.removeEventListener('scroll', this.#place, true)
    this.#panel?.remove()
    this.#panel = null
  }

  #closeOnEscape(event) {
    if (event.key !== 'Escape' || event.defaultPrevented) return

    event.stopPropagation()
    this.close()
  }

  // Some inputs, like the date picker and tags, hide the one marked `autofocus` behind their own.
  #focusInput() {
    if (this.#panel?.contains(document.activeElement)) return

    const inputs = this.#panel?.querySelectorAll('input, select, textarea, [contenteditable]') ?? []
    Array.from(inputs).find((input) => input.tabIndex >= 0 && input.checkVisibility())?.focus()
  }

  get #onShow() {
    return this.element.matches('.inline-edit-cell--show')
  }

  #stayInPlace = () => returnToField(this.element)

  // A saved row is about to be replaced, or removed. The new one selects itself again, under the id it has by then.
  #releaseRow({ detail: { fetchResponse } }) {
    if (!fetchResponse.succeeded || !fetchResponse.contentType?.startsWith('text/vnd.turbo-stream.html')) return

    this.application.getControllerForElementAndIdentifier(this.element, 'item-selector')?.removeFromSelected()
  }

  // The record or the user's access changed since the table loaded, so show the table as it is now.
  #reload(event) {
    event.preventDefault()
    Turbo.visit(window.location.href, { action: 'replace' })
  }

  // What the server needs to draw this row again under the page's columns.
  #url(path) {
    const url = new URL(path, window.location.origin)
    const checkbox = this.element.querySelector('[data-item-select-all-target="itemCheckbox"]')

    url.searchParams.set('inline_edit[index]', this.element.dataset.index ?? '')
    url.searchParams.set('inline_edit[checked]', checkbox?.checked ?? false)
    this.columnsValue.forEach((label) => url.searchParams.append('inline_edit[columns][]', label))

    return url.toString()
  }

  // Fixed, because the table scrolls sideways in a container that would clip it.
  #place = () => {
    if (!this.#panel) return

    const cell = this.#panel.parentElement.getBoundingClientRect()
    this.#panel.style.minWidth = `${cell.width}px`
    this.#panel.style.setProperty('--inline-edit-height', `${cell.height}px`)

    const { width, height } = this.#panel.getBoundingClientRect()
    const isRtl = getComputedStyle(this.#panel).direction === 'rtl'
    const left = isRtl ? cell.right - width : cell.left
    const clamp = (value, size, viewport) => Math.max(VIEWPORT_MARGIN, Math.min(value, viewport - size - VIEWPORT_MARGIN))

    this.#panel.style.left = `${clamp(left, width, window.innerWidth)}px`
    this.#panel.style.top = `${clamp(cell.top, height, window.innerHeight)}px`
  }
}
