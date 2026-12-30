import { AttributeObserver, Controller } from '@hotwired/stimulus'
import { setSelection, takeSelection } from '../index_state'

const MAX_ACTION_URL_LENGTH = 6000

export default class extends Controller {
  static targets = [
    'itemCheckbox',
    'checkbox',
    'selectAllOverlay',
    'unselectedMessage',
    'selectedMessage',
  ]

  static values = {
    page: Number,
    pageCount: Number,
    selectedAll: Boolean,
    selectedAllQuery: String,
  }

  #settingItems = false

  #handledSelection

  connect() {
    this.resourceName = this.element.dataset.resourceName
    // Read it before anything on the page can change the selection and overwrite it.
    const rememberedIds = takeSelection(this.resourceName, this.stateUrl, this.page)

    this.selectedResourcesObserver = new AttributeObserver(this.element, 'data-selected-resources', this)
    this.selectedResourcesObserver.start()

    // The action links carry the index query from the start, so an action's fields and messages can read it
    // even when nothing is selected.
    this.updateLinks('resourceIds')

    // Wait for the rows' item-selector controllers to connect; they apply the selection.
    if (rememberedIds.length > 0) {
      Promise.resolve().then(() => this.restoreSelection(rememberedIds))
    }
  }

  // A has-many table pages inside its own frame, so that frame's URL tells its pages apart.
  get stateUrl() {
    return this.element.closest('turbo-frame[src]')?.src || window.location.href
  }

  // An ejected table template from before the page value existed falls back to the URL's page, so its
  // selections still stay apart per page instead of all sharing page 0.
  get page() {
    if (this.hasPageValue) return this.pageValue

    return parseInt(new URL(this.stateUrl, window.location.href).searchParams.get('page'), 10) || 1
  }

  restoreSelection(ids) {
    if (!this.element.isConnected) return

    this.setItems(this.itemCheckboxTargets.filter((checkbox) => {
      const resourceId = checkbox.closest('[data-resource-id]')?.dataset?.resourceId

      return !checkbox.checked && ids.includes(resourceId)
    }), true)
  }

  elementAttributeValueChanged(element) {
    // A page-wide toggle writes the attribute once per row, and every record of the batch reads the final value.
    const value = element.dataset.selectedResources
    if (value === this.#handledSelection) return
    this.#handledSelection = value
    queueMicrotask(() => { this.#handledSelection = undefined })

    // Check if anything is selected.
    const selectedResources = JSON.parse(value)

    setSelection(this.resourceName, this.stateUrl, this.page, selectedResources.map(String))

    if (!this.hasCheckboxTarget) return

    // If all are selected, mark the checkbox as checked.
    // Table rows and grid cards both carry an item checkbox.
    const rowCount = this.itemCheckboxTargets.length
    // Reset the checkbox
    this.checkboxTarget.indeterminate = false
    this.checkboxTarget.checked = false

    if (selectedResources.length === rowCount) {
      this.checkboxTarget.checked = true
    } else if (selectedResources.length === 0) {
      // If nothing is selected, mark the checkbox as unchecked.
      this.checkboxTarget.checked = false
    } else if (selectedResources.length > 0 && selectedResources.length < rowCount) {
      // If some are selected, mark the checkbox as indeterminate.
      this.checkboxTarget.indeterminate = true
    }
  }

  disconnect() {
    this.selectedResourcesObserver.stop()
  }

  deselectAll() {
    this.setItems(this.itemCheckboxTargets.filter((checkbox) => checkbox.checked), false)

    if (this.hasCheckboxTarget) {
      this.checkboxTarget.checked = false
    }

    if (this.selectAllEnabled()) {
      this.selectAllOverlay(false)
      this.resetUnselected()
    }
  }

  toggle(event) {
    const checked = !!event.target.checked
    this.setItems(this.itemCheckboxTargets.filter((checkbox) => checkbox.checked !== checked), checked)

    if (this.selectAllEnabled()) {
      this.selectAllOverlay(checked)

      // When de-selecting everything, ensure the selectAll toggle is false and hide overlay.
      if (!checked) {
        this.resetUnselected()
      }
    }
  }

  // selectRow reads every row, so it runs once after the batch instead of once per row's input event.
  setItems(checkboxes, checked) {
    this.#settingItems = true
    const changed = checkboxes.filter((checkbox) => this.setItem(checkbox, checked)).length > 0
    this.#settingItems = false

    if (changed) this.selectRow()
  }

  // click() makes the browser recompute styles once per row. Input and change reach a click's handlers, minus the
  // shift-range one; setItems runs selectRow once after the batch.
  setItem(checkbox, checked) {
    // click() leaves a disabled checkbox alone; setting checked would not.
    if (checkbox.disabled) return false

    checkbox.checked = checked
    checkbox.dispatchEvent(new Event('input', { bubbles: true }))
    checkbox.dispatchEvent(new Event('change', { bubbles: true }))

    return true
  }

  selectRow() {
    if (this.#settingItems) return

    let allSelected = true
    // eslint-disable-next-line no-return-assign
    this.itemCheckboxTargets.forEach((checkbox) => allSelected = allSelected && checkbox.checked)

    if (this.hasCheckboxTarget) {
      this.checkboxTarget.checked = allSelected
    }

    if (this.selectAllEnabled()) {
      this.selectAllOverlay(allSelected)
      this.resetUnselected()
    }

    this.updateLinks('resourceIds')
  }

  selectAll(event) {
    event.preventDefault()

    this.selectedAllValue = !this.selectedAllValue
    this.unselectedMessageTarget.classList.toggle('hidden')
    this.selectedMessageTarget.classList.toggle('hidden')

    if (this.selectedAllValue) {
      this.updateLinks('selectedQuery')
    } else {
      this.updateLinks('resourceIds')
    }
  }

  updateLinks(param) {
    const actionButtons = document.querySelectorAll(`a[data-actions-picker-target][data-resource-name="${this.resourceName}"]`)
    actionButtons.forEach((link) => {
      try {
        const url = new URL(link.href)

        Array.from(url.searchParams.keys())
          .filter((key) => key.startsWith('fields['))
          .forEach((key) => url.searchParams.delete(key))

        if (param === 'resourceIds') {
          const resourceIds = JSON.parse(this.element.dataset.selectedResources).join(',')
          url.searchParams.set('fields[avo_resource_ids]', resourceIds)
          url.searchParams.set('fields[avo_selected_all]', 'false')
        } else if (param === 'selectedQuery') {
          url.searchParams.set('fields[avo_selected_all]', 'true')
        }

        if (this.indexQueryAvailable()) {
          url.searchParams.set('fields[avo_index_query]', this.selectedAllQueryValue)

          // Puma and nginx reject request lines around 8-10 KB. Only select all needs the query to open the
          // modal; without it, the modal texts see no index_query and handle still gets it from the form.
          if (param !== 'selectedQuery' && url.toString().length > MAX_ACTION_URL_LENGTH) {
            url.searchParams.delete('fields[avo_index_query]')
          }
        }

        link.href = url.toString()
      } catch (error) {
        console.error('Error updating link:', link, error)
      }
    })
  }

  resetUnselected() {
    this.selectedAllValue = false
    this.unselectedMessageTarget.classList.remove('hidden')
    this.selectedMessageTarget.classList.add('hidden')
  }

  selectAllOverlay(show) {
    if (show) {
      this.selectAllOverlayTarget.classList.remove('hidden')
    } else {
      this.selectAllOverlayTarget.classList.add('hidden')
    }
  }

  // True if there are more pages available and if query encryption run successfully
  selectAllEnabled() {
    return this.pageCountValue > 1 && this.indexQueryAvailable()
  }

  // A view type renders 'select_all_disabled' when it can't encrypt the query, and a custom one may render none
  indexQueryAvailable() {
    return this.selectedAllQueryValue !== '' && this.selectedAllQueryValue !== 'select_all_disabled'
  }
}
