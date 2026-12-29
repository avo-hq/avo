import { Controller } from '@hotwired/stimulus'
import DOMPurify from 'dompurify'
import EasyMDE from 'easymde'

export default class extends Controller {
  static targets = ['element']

  get view() {
    return this.elementTarget.dataset.view
  }

  get componentOptions() {
    try {
      return JSON.parse(this.elementTarget.dataset.componentOptions)
    } catch (error) {
      return {}
    }
  }

  get isDark() {
    return document.documentElement.classList.contains('dark')
  }

  get resolvedTheme() {
    return this.isDark ? 'monokai' : 'default'
  }

  connect() {
    const options = {
      element: this.elementTarget,
      spellChecker: this.componentOptions.spell_checker,
      autoRefresh: { delay: 500 },
      theme: this.resolvedTheme,
      // Keeps the textarea current while typing, not only on submit, so the unsaved changes check sees edits.
      forceSync: true,
      // EasyMDE keeps raw HTML in the preview, and the markdown can come from end users.
      renderingConfig: { sanitizerFunction: (html) => DOMPurify.sanitize(html) },
    }

    if (this.view === 'show') {
      options.toolbar = false
      options.status = false
    }

    this.easyMde = new EasyMDE(options)
    if (this.view === 'show') {
      this.easyMde.codemirror.options.readOnly = true
    }

    this.easyMde.codemirror.on('keydown', (_cm, event) => {
      if (event.key === 'Escape') {
        this.easyMde.codemirror.getInputField().blur()
      }
    })

    const vm = this
    this.observer = new MutationObserver(() => {
      vm.easyMde.codemirror.setOption('theme', vm.resolvedTheme)
    })
    this.observer.observe(document.documentElement, { attributes: true, attributeFilter: ['class'] })
  }

  disconnect() {
    if (this.observer) this.observer.disconnect()
    if (this.easyMde) {
      // toTextArea leaves the document listener that closes full screen on Escape
      this.easyMde.cleanup()
      this.easyMde.toTextArea()
      this.easyMde = null
    }
  }
}
