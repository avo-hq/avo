// Opt in with `static blessings = [elementProperties]` and `static elements = { item: '.item' }`.
// Query on access so Turbo replacements are visible without reconnecting the controller.
export default function elementProperties(controller) {
  const properties = {}
  Object.entries(controller.elements).forEach(([name, selector]) => {
    properties[`${name}Element`] = { get: () => document.querySelector(selector) }
    properties[`${name}Elements`] = { get: () => document.querySelectorAll(selector) }
  })
  return properties
}
