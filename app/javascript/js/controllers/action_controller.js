import { Controller } from '@hotwired/stimulus'
import { clearSelections } from '../index_state'

// Trix, Tiptap and the tags field edit a contenteditable element.
const INTERACTIVE_CONTROLS = 'input:not([type="hidden"]), select, textarea, [contenteditable]:not([contenteditable="false"])'

export default class extends Controller {
  static targets = ['resourceIds', 'form', 'selectedAll', 'indexQuery', 'requiredField']

  static values = {
    confirmation: Boolean,
    resourceName: String,
  }

  connect() {
    if (this.resourceIdsTarget.value === '') {
      this.resourceIdsTarget.value = this.resourceIds
    }

    // Select all checkbox
    this.selectedAllTarget.value = this.selectionOptions.itemSelectAllSelectedAllValue

    // Encrypted and encoded index query when it is present (index view)
    if (this.selectionOptions.itemSelectAllSelectedAllQueryValue) {
      this.indexQueryTarget.value = this.selectionOptions.itemSelectAllSelectedAllQueryValue
    }

    if (this.confirmationValue) {
      this.element.classList.remove('hidden')
    } else {
      this.formTarget.requestSubmit()
    }
  }

  submit(event) {
    // Without the confirmation modal the user never sees the fields, so there's nothing for them to fill in.
    if (this.confirmationValue && !this.validateRequiredFields()) {
      event.preventDefault()

      return
    }

    // Once an action runs on the selection, coming back to the index shouldn't select those rows again.
    clearSelections(this.resourceNameValue)
  }

  validateRequiredFields() {
    const emptyFields = this.requiredFieldTargets.filter((field) => this.requiredFieldApplies(field) && !this.requiredFieldFilled(field))

    this.requiredFieldTargets.forEach((field) => this.toggleRequiredFieldError(field, emptyFields.includes(field)))

    if (emptyFields.length === 0) {
      return true
    }

    // A key_value field without rows has no input yet, so its add-row button takes the focus.
    const firstEmptyControl = this.interactiveControls(emptyFields[0])[0] ?? emptyFields[0].querySelector('.field-wrapper__input :is(a[href], button)')
    firstEmptyControl?.focus()

    return false
  }

  // Runs on every keystroke, so it only checks the fields showing an error: rich text is parsed to be checked.
  clearFilledRequiredFields() {
    this.requiredFieldTargets.forEach((field) => {
      const error = field.querySelector('[data-action-target~="requiredFieldError"]')

      if (error && !error.hidden && this.requiredFieldFilled(field)) {
        this.toggleRequiredFieldError(field, false)
      }
    })
  }

  // A field the user can't see or change can't hold back the submit.
  requiredFieldApplies(field) {
    return field.getClientRects().length > 0 && this.submittedControls(field).length > 0
  }

  requiredFieldFilled(field) {
    const controls = this.submittedControls(field)
    // Rails pairs every checkbox with a hidden input that always sends a value, so only a checked choice counts.
    const choices = controls.filter((control) => control.type === 'checkbox' || control.type === 'radio')

    if (choices.length > 0) {
      return choices.some((control) => control.checked)
    }

    // Rails keeps the last value of a repeated name, as when a search box shares its name with the id it picks.
    const lastOfEachName = controls.filter((control, index) => control.name.endsWith('[]') || controls.findLastIndex((other) => other.name === control.name) === index)

    return lastOfEachName.some((control) => {
      if (control.tagName === 'SELECT') {
        return [...control.selectedOptions].some((option) => option.value !== '')
      }

      return this.valueFilled(control.value, field.dataset.fieldType)
    })
  }

  // Rich text sends markup even when it shows only whitespace, and key_value sends its rows as a JSON object.
  valueFilled(value, fieldType) {
    if (['trix', 'tiptap', 'rhino'].includes(fieldType)) {
      const { body } = new DOMParser().parseFromString(value, 'text/html')

      return body.textContent.trim() !== '' || body.querySelector('img, figure') !== null
    }

    if (fieldType === 'key_value') {
      return Object.keys(JSON.parse(value) ?? {}).some((key) => key.trim() !== '')
    }

    return value.trim() !== ''
  }

  toggleRequiredFieldError(field, invalid) {
    const error = field.querySelector('[data-action-target~="requiredFieldError"]')

    if (error) {
      error.hidden = !invalid
    }

    this.interactiveControls(field).forEach((control) => {
      control.classList.toggle('input-field--error', invalid)

      if (invalid) {
        control.setAttribute('aria-invalid', 'true')
      } else {
        control.removeAttribute('aria-invalid')
      }
    })
  }

  // The inputs that become the action's params. Others inside a field, like Trix's link box, don't count.
  submittedControls(field) {
    return [...field.querySelectorAll('input[name^="fields["], select[name^="fields["], textarea[name^="fields["]')].filter((control) => !control.disabled)
  }

  // What the user sees and edits. A date field submits a hidden input and shows another one.
  interactiveControls(field) {
    return [...field.querySelectorAll(INTERACTIVE_CONTROLS)].filter((control) => !control.disabled && control.getClientRects().length > 0)
  }

  get resourceIds() {
    try {
      return JSON.parse(this.selectionOptions.selectedResources)
    } catch (error) {
      return []
    }
  }

  get selectionOptions() {
    try {
      return document.querySelector(`[data-selected-resources-name="${this.resourceNameValue}"]`).dataset
    } catch (error) {
      return []
    }
  }
}
