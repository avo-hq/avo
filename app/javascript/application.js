// eslint-disable-next-line import/no-extraneous-dependencies
import 'core-js/stable'
// eslint-disable-next-line import/no-extraneous-dependencies
import 'chartkick/chart.js/chart.esm'
import './js/chart_css_colors'
import Mapkick from 'mapkick'
import mapboxgl from 'mapbox-gl'
import 'regenerator-runtime/runtime'
import * as ActiveStorage from '@rails/activestorage'
import { Turbo } from '@hotwired/turbo-rails'
import { install } from '@github/hotkey'
import tippy from 'tippy.js'

import { LocalStorageService } from './js/local-storage-service'
import { attachHotkeyFeedback, installGlobalHotkeys } from './js/global_hotkeys'
import nearestTopLayer from './js/helpers/top_layer'

import './js/active-storage'
import './js/controllers'
import './js/custom-confirm'
import './js/custom-stream-actions'

function installHotkeys(root = document) {
  root.querySelectorAll('[data-hotkey]').forEach((el) => {
    install(el)
    attachHotkeyFeedback(el)
  })
}

Mapkick.use(mapboxgl)

window.Avo.localStorage = new LocalStorageService()

window.Turbolinks = Turbo

installGlobalHotkeys()

function initTippy() {
  tippy('[data-tippy="tooltip"]', {
    theme: 'basic',
    // Text by default. Only `avo_tooltip_attributes` opts in, per element, for safe strings.
    allowHTML: false,
    // Default is <body>; a tooltip whose trigger lives in a top-layer modal
    // would then paint under it, so append into the modal (see helpers/top_layer).
    appendTo: (reference) => nearestTopLayer(reference) ?? document.body,
    // Hover-only. Default 'mouseenter focus' fires when something else (e.g. a
    // dropdown menu auto-focusing its active item on open) puts focus on the
    // trigger — which would surface the tooltip without user intent.
    trigger: 'mouseenter',
    content(reference) {
      const title = reference.getAttribute('title')
      reference.removeAttribute('title')
      reference.removeAttribute('data-tippy')

      // Identify elements that have tippy tooltip with the has-data-tippy attribute
      // Store the title on the attribute
      // Used to revert data-tippy and title attributes before cache
      reference.setAttribute('has-data-tippy', title)

      return title
    },
    onShow(tooltipInstance) {
      // Don't render tooltip if there is no content.
      if (tooltipInstance.props.content === null || tooltipInstance.props.content.length === 0) {
        return false
      }

      return tooltipInstance
    },
  })
}

window.initTippy = initTippy

// Worked-for timer for running updates.
const updateWorkedTimer = () => {
  const workedSpan = document.querySelector('.status-page__updates-worked')
  if (!workedSpan) return

  let workedSeconds = parseInt(workedSpan.dataset.workedInitial) || 0
  const workedDisplay = workedSpan.querySelector('span')

  workedDisplay.textContent = workedSeconds
  workedSeconds++

  workedSpan.dataset.workedInitial = workedSeconds
}

let updateWorkedTimerInterval
document.addEventListener('turbo:load', () => {
  if (updateWorkedTimerInterval) clearInterval(updateWorkedTimerInterval)
  updateWorkedTimerInterval = setInterval(updateWorkedTimer, 1000)
})

// A hovered tooltip whose trigger a stream takes out never gets its mouseleave, so it would stay on screen. A morph
// keeps the elements it matches, and their tooltips with them.
function destroyTooltipsRemovedBy(stream) {
  if (!['replace', 'update', 'remove'].includes(stream.action) || stream.getAttribute('method') === 'morph') return

  stream.targetElements.forEach((target) => {
    const triggers = [...target.querySelectorAll('[has-data-tippy]')]
    // `update` swaps the target's children and keeps the target.
    if (stream.action !== 'update') triggers.push(target)
    // eslint-disable-next-line no-underscore-dangle
    triggers.forEach((trigger) => trigger._tippy?.destroy())
  })
}

ActiveStorage.start()

document.addEventListener('turbo:before-stream-render', (event) => {
  destroyTooltipsRemovedBy(event.target)

  // We're using the timeout feature so we can fake the `turbo:after-stream-render` event
  setTimeout(() => {
    initTippy()
  }, 1)
})

document.addEventListener('turbo:frame-render', (e) => {
  if (window.Avo?.configuration?.hotkeys?.enabled !== false) installHotkeys(e.target)
})

document.addEventListener('turbo:load', () => {
  // Turbo replaces head metadata but preserves the active scheme on <html>.
  const schemeMeta = document.querySelector('meta[name="color-scheme"]')
  if (schemeMeta) {
    const scheme = ['light', 'dark'].find((value) => document.documentElement.classList.contains(`scheme-${value}`))
    schemeMeta.content = scheme || 'light dark'
  }

  // Badge visibility preference is restored pre-paint on <html> in
  // _color_theme_override.html.erb; the class persists across Turbo navigations.
  if (window.Avo?.configuration?.hotkeys?.enabled !== false) installHotkeys()
  initTippy()

  setTimeout(() => {
    document.body.classList.remove('turbo-loading')
  }, 1)
})

document.addEventListener('turbo:frame-load', () => {
  initTippy()

  // Handles turbo bug with lazy loading
  // https://github.com/hotwired/turbo/issues/886
  // Remove when PR https://github.com/hotwired/turbo/pull/1227 is merged
  document
    .querySelectorAll('turbo-frame[loading="lazy"][complete]')
    .forEach((frame) => frame.removeAttribute('loading'))
})

document.addEventListener('turbo:before-fetch-response', async (e) => {
  // Manual frames handle their own deferred-load failures inline and call
  // `stopImmediatePropagation()` (see manual_frame_controller.js), so this
  // global handler never sees them. We intentionally do NOT skip on the
  // `data-manual-frame` attribute: once a manual frame has loaded, a later
  // navigation inside its content that 500s should still fall through to the
  // /failed_to_load page like any other frame.
  if (e.detail.fetchResponse.response.status === 500) {
    const { id, src } = e.target
    // Don't try to redirect to failed to load if this is already a redirection to failed to load and crashed somewhere.
    // You'll end up with a request loop.
    if (!e.detail.fetchResponse?.response?.url?.includes('/failed_to_load')) {
      e.target.removeAttribute('loading')

      e.target.src = `${window.Avo.configuration.root_path}/failed_to_load?turbo_frame=${id}&src=${src}`
    }
  }
})

document.addEventListener('turbo:visit', () => {
  document.body.classList.add('turbo-loading')
})
document.addEventListener('turbo:submit-start', () => document.body.classList.add('turbo-loading'))
document.addEventListener('turbo:submit-end', () => document.body.classList.remove('turbo-loading'))
document.addEventListener('turbo:before-cache', () => {
  document.querySelectorAll('[data-turbo-remove-before-cache]').forEach((element) => element.remove())

  // Revert data-tippy and title attributes stored on the has-data-tippy attribute
  document.querySelectorAll('[has-data-tippy]').forEach((element) => {
    element.setAttribute('data-tippy', 'tooltip')
    element.setAttribute('title', element.getAttribute('has-data-tippy'))
    element.removeAttribute('has-data-tippy')
  })
})

// Watch for live changes when the user has "auto" as the default setting.
window.matchMedia('(prefers-color-scheme: dark)').addEventListener('change', (event) => {
  if (!document.documentElement.classList.contains('scheme-auto')) return

  const method = event.matches ? 'add' : 'remove'

  document.documentElement.classList[method]('dark')
})

window.Avo = window.Avo || { configuration: {} }

window.Avo.menus = {
  resetCollapsedState() {
    Array.from(document.querySelectorAll('[data-menu-key-param]'))
      .map((i) => i.getAttribute('data-menu-key-param'))
      .filter(Boolean)
      .forEach((key) => {
        window.localStorage.removeItem(key)
      })
  },
}
