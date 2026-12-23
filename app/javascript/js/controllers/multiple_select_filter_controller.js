import SelectFilterController from './select_filter_controller'

export default class extends SelectFilterController {
  getFilterValue() {
    const filterValue = Array.from(this.selectorTarget.selectedOptions).map(({ value }) => value)

    return filterValue.length === 0 ? null : filterValue
  }
}
