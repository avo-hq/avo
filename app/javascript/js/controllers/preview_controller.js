import { Controller } from '@hotwired/stimulus'
import tippy from 'tippy.js'

export default class extends Controller {
  static values = {
    url: String,
  }

  connect() {
    const vm = this

    this.tippyInstance = tippy(vm.context.element, {
      content: "loading...",
      allowHTML: true,
      theme: 'preview',
      maxWidth: 550,
      async onShow(instance) {
        const request = fetch(vm.urlValue)
        vm.request = request
        try {
          const response = await request
          if (!response.ok) throw new Error(response.statusText)
          instance.setContent(await response.text())
        } catch {
          // Nothing to preview. The next hover asks again, and an older failure leaves that one alone.
          if (vm.request === request) instance.hide()
        }
      },
    })
  }

  disconnect() {
    if (this.tippyInstance) {
      this.tippyInstance.destroy()
      this.tippyInstance = null
    }
  }
}
