import { Controller } from '@hotwired/stimulus'

// Keeps a table's column names below the breadcrumbs while the page scrolls.
//
// The table scrolls sideways in its own container. Browsers with single-axis scroll containers can still stick the
// header to the page from in there. In the others, a table that fits needs no container, and for a wider one this
// controller moves the header down as the page scrolls.
export default class extends Controller {
  connect() {
    this.requestUpdate = this.requestUpdate.bind(this)
    this.update = this.update.bind(this)
    this.table = this.element.querySelector('table')
    this.header = this.table.tHead
    // The breadcrumbs can wrap, so they are measured. A layout without them pins the header below the navbar.
    this.bar = document.querySelector('.breadcrumbs') || document.querySelector('.top-navbar')
    // Checking `overflow: auto clip` instead would also pass in browsers that only parse it.
    this.native = CSS.supports('named-feature(single-axis-scroll-container)')
    this.element.classList.toggle('sticky-table--native', this.native)

    // The body's size stands in for anything above the table that grows and pushes it down without a scroll.
    this.resizeObserver = new ResizeObserver(this.requestUpdate)
    this.resizeObserver.observe(this.bar)
    this.resizeObserver.observe(this.header)
    this.resizeObserver.observe(document.body)
    window.addEventListener('scroll', this.requestUpdate, { passive: true })
    this.update()
  }

  disconnect() {
    cancelAnimationFrame(this.frame)
    this.resizeObserver.disconnect()
    window.removeEventListener('scroll', this.requestUpdate)
  }

  requestUpdate() {
    cancelAnimationFrame(this.frame)
    this.frame = requestAnimationFrame(this.update)
  }

  update() {
    const barBottom = parseFloat(getComputedStyle(this.bar).top) + this.bar.getBoundingClientRect().height
    const headerHeight = this.header.offsetHeight
    const { top, bottom } = this.table.getBoundingClientRect()
    const inset = top - this.element.getBoundingClientRect().top
    // Above the header stay 1px of page, the card's 1px border and its padding, so it pins looking as it does at rest.
    // On a whole device pixel, or a zoomed page blurs the border.
    const offset = Math.ceil((barBottom + 2) * window.devicePixelRatio) / window.devicePixelRatio + inset

    document.documentElement.style.setProperty('--breadcrumbs-bottom', `${barBottom}px`)
    this.element.style.setProperty('--sticky-table-inset', `${inset}px`)
    this.element.style.setProperty('--sticky-table-offset', `${offset}px`)
    this.element.style.setProperty('--sticky-table-header-height', `${headerHeight}px`)
    this.element.classList.toggle('sticky-table--pinned', top < offset)

    if (!this.native) {
      const scroller = this.table.parentElement
      // The widths are rounded, so a table that fits can measure 1px wider.
      const fits = this.table.offsetWidth + 2 * inset <= scroller.clientWidth + 1
      this.element.classList.toggle('sticky-table--fits', fits)

      const room = bottom - top - headerHeight
      this.header.style.setProperty('--sticky-table-shift', `${Math.min(Math.max(offset - top, 0), room)}px`)
    }
  }
}
