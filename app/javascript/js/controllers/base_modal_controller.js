import { Controller } from '@hotwired/stimulus'
import { pushModal, removeModal, topmostModal } from '../helpers/modal_stack'

/**
 * Shared behaviour for both modal strategies (destroy & toggle).
 * Not registered with Stimulus directly — subclasses are.
 *
 * The modal is a native popover (`popover="manual"`) rendered in the top layer.
 * Enter/leave animations are pure CSS (`@starting-style` + `transition-behavior:
 * allow-discrete`); this controller only opens/closes the popover and manages the
 * `modal-open` body state.
 */
export default class extends Controller {
  static targets = ['modal', 'card']

  // Fallback for removing an ephemeral modal when no leave transition fires
  // (e.g. prefers-reduced-motion). Keep >= the --modal-transition-duration CSS var.
  static TRANSITION_MS = 90

  static values = {
    closeModalOnBackdropClick: { type: Boolean, default: true },
  }

  // -- lifecycle ------------------------------------------------------------

  connectModal() {
    this.handleKeydown = this.handleKeydown.bind(this)
    this.handleSubmitHotkey = this.handleSubmitHotkey.bind(this)
    document.addEventListener('keydown', this.handleKeydown)
    // On the modal rather than the document so it runs before @github/hotkey's document listener,
    // which skips events we have already handled (defaultPrevented).
    this.modalTarget.addEventListener('keydown', this.handleSubmitHotkey)
  }

  disconnectModal() {
    document.removeEventListener('keydown', this.handleKeydown)
    this.modalTarget.removeEventListener('keydown', this.handleSubmitHotkey)
    this.removeModalOpen()
  }

  // -- shared actions -------------------------------------------------------

  handleKeydown(event) {
    if (event.key !== 'Escape' || !this.isOpen() || !this.isTopmost()) return

    event.preventDefault()
    event.stopImmediatePropagation()

    // Escape dismisses, or — when backdrop/Escape closing is disabled — nods "no".
    if (this.closeModalOnBackdropClickValue) {
      this.closeModal()
    } else {
      this.nudge()
    }
  }

  // Not left to a `data-hotkey` on the submit button: @github/hotkey ignores keys typed in fields and is
  // installed on turbo:load / turbo:frame-render only, so a modal a Turbo Stream inserts never gets it.
  handleSubmitHotkey(event) {
    if (event.key !== 'Enter' || !(event.metaKey || event.ctrlKey)) return
    if (event.repeat || event.isComposing || event.defaultPrevented) return
    if (window.Avo?.configuration?.hotkeys?.enabled === false) return
    if (!this.isOpen() || !this.isInnermostModalFor(event.target)) return

    const form = this.findForm(event.target)
    if (!form) return

    // Claim the key even when the submitter is disabled or hidden (hide_confirm_button): otherwise the
    // browser's implicit submission or a hotkey on the page behind the modal would act on it.
    event.preventDefault()

    const submitter = this.findSubmitter(form)
    if (!submitter || submitter.disabled) return

    this.flashHotkeyBadge(submitter)
    form.requestSubmit(submitter)
  }

  /** Explicit close — wired to buttons (Cancel, the X, etc.). Always closes. */
  close() {
    this.closeModal()
  }

  /**
   * Backdrop click — wired via data-action="click->…#closeOnBackdrop" on the
   * modal element. The native `::backdrop` sits behind the modal, so a click on
   * the empty centering area lands on the modal element itself (event.target ===
   * the modal). Clicks bubbling up from buttons/card content are ignored here so
   * they don't double-fire alongside their own #close action.
   */
  // A press on the card released over the backdrop (a drag, or a date picker opening under the cursor) still sends
  // its click to the modal element, so only a press that started on the backdrop counts, as in the image lightbox.
  trackPointerDown(event) {
    this.pointerDownOnBackdrop = event.target === this.modalTarget
  }

  closeOnBackdrop(event) {
    const pressedOnBackdrop = this.pointerDownOnBackdrop
    this.pointerDownOnBackdrop = false
    if (event.target !== this.modalTarget || !pressedOnBackdrop) return

    // When dismissal is disabled, shake the card to signal "no" instead of closing.
    if (!this.closeModalOnBackdropClickValue) {
      this.nudge()
      return
    }

    this.closeModal()
  }

  /**
   * Head-shake "no" on the card — used when the modal refuses to dismiss. The
   * remove + reflow + re-add lets the animation restart on rapid repeat attempts.
   */
  nudge() {
    if (!this.hasCardTarget) return

    const card = this.cardTarget
    card.classList.remove('modal__card--nudge')
    void card.offsetWidth // force reflow so the animation replays
    card.classList.add('modal__card--nudge')
    card.addEventListener('animationend', () => card.classList.remove('modal__card--nudge'), { once: true })
  }

  // -- helpers --------------------------------------------------------------

  isInnermostModalFor(element) {
    const identifier = this.identifier
    return element.closest?.(`[data-${identifier}-target~="modal"]`) === this.modalTarget
  }

  // The form being typed in wins; actions and edit-in-modal wrap the modal in their form.
  findForm(target) {
    return target.closest('form')
      ?? this.modalTarget.closest('form')
      ?? this.modalTarget.querySelector('[data-hotkey="Mod+Enter"]')?.form
      ?? this.modalTarget.querySelector('form')
  }

  /**
   * The button a click would use: the one advertising Cmd+Return, else the last submit button in
   * the modal's footer (Avo puts the primary action last), else the form's last submit button.
   */
  findSubmitter(form) {
    const selector = 'button[type="submit"], input[type="submit"]'
    const submitButtons = (root) => Array.from(root?.querySelectorAll(selector) ?? [])
      .filter((button) => button.form === form)

    const inModal = submitButtons(this.modalTarget)

    return inModal.find((button) => button.matches('[data-hotkey="Mod+Enter"]'))
      ?? submitButtons(this.modalTarget.querySelector('.modal__controls')).at(-1)
      ?? inModal.at(-1)
      ?? submitButtons(form).at(-1)
  }

  // Same feedback hotkeyFireHandler gives when @github/hotkey fires the button.
  flashHotkeyBadge(submitter) {
    submitter?.querySelectorAll('kbd').forEach((kbd) => {
      kbd.classList.add('kbd--called')
      kbd.addEventListener('transitionend', () => kbd.classList.remove('kbd--called'), { once: true })
    })
  }

  addModalOpen() {
    pushModal(this.modalTarget)
  }

  removeModalOpen() {
    removeModal(this.modalTarget)
  }

  dispatchClose() {
    this.topmostModal()?.focus()
    document.dispatchEvent(new Event('modal-controller:close'))
  }

  topmostModal() {
    return topmostModal()
  }

  isTopmost() {
    return this.topmostModal() === this.modalTarget
  }

  // -- subclass contract (override in each strategy) ------------------------

  /** @abstract */
  closeModal() {
    throw new Error('Subclass must implement closeModal()')
  }

  /** @abstract */
  isOpen() {
    throw new Error('Subclass must implement isOpen()')
  }
}
