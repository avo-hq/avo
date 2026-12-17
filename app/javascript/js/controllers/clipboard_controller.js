import Clipboard from '@stimulus-components/clipboard'

// The copied-state icon lives once in the layout instead of in every copy button's markup.
export default class extends Clipboard {
  copied() {
    this.successContentValue ||= document.getElementById('clipboard-success-content')?.innerHTML || ''
    super.copied()
  }
}
