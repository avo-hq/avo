import { Controller } from '@hotwired/stimulus'

// Keeps a table's column names below the breadcrumbs while the page scrolls.
//
// The table scrolls sideways in its own container. Browsers with single-axis scroll containers can still stick the
// header to the page from in there. In the others, a table that fits needs no container, and for a wider one this
// controller moves the header down as the page scrolls.
export default class extends Controller {
  connect() {
    this.update = this.update.bind(this)
    this.table = this.element.querySelector('table')
    this.header = this.table.tHead
    // The breadcrumbs can wrap, so they are measured. A layout without them pins the header below the navbar.
    this.bar = document.querySelector('.breadcrumbs') || document.querySelector('.top-navbar')
    // Checking `overflow: auto clip` instead would also pass in browsers that only parse it.
    this.native = CSS.supports('named-feature(single-axis-scroll-container)')
    this.element.classList.toggle('sticky-table--native', this.native)

    // The body's size stands in for anything above the table that grows and pushes it down without a scroll.
    this.resizeObserver = new ResizeObserver(this.update)
    ;[this.bar, this.header, document.body].forEach((element) => this.resizeObserver.observe(element))
    window.addEventListener('scroll', this.update, { passive: true })
  }

  disconnect() {
    this.resizeObserver.disconnect()
    window.removeEventListener('scroll', this.update)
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

    if (this.native) return

    const scroller = this.table.parentElement
    const fits = scroller.scrollWidth <= scroller.clientWidth
    const shift = fits ? 0 : Math.min(Math.max(offset - top, 0), bottom - top - headerHeight)

    this.element.classList.toggle('sticky-table--fits', fits)
    this.element.style.setProperty('--sticky-table-shift', `${shift}px`)
  }
}
