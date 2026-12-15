import Chartkick from 'chartkick'

// A theme sets --chart-color-1..10 in CSS. A canvas cannot read var(), so resolve them each time a chart draws and
// keep the Ruby colors for any slot the theme leaves unset. Ten slots, cycled the way chart_color cycles them.
const cssColor = (index) => getComputedStyle(document.documentElement).getPropertyValue(`--chart-color-${(index % 10) + 1}`).trim()

// A pie colors per slice (an array); a line, bar or area colors per series, by dataset index. Chartkick fills bars and
// areas with the series color at an alpha, so a theme color keeps that alpha.
const COLOR_KEYS = ['backgroundColor', 'borderColor', 'pointBackgroundColor', 'pointHoverBackgroundColor']
// A canvas context serializes rgb(), short hex and named colors as #rrggbb, and ignores a color it cannot parse.
const context = document.createElement('canvas').getContext('2d')
const normalize = (color) => {
  const parse = (start) => {
    context.fillStyle = start
    context.fillStyle = color
    return context.fillStyle
  }
  const parsed = parse('#000000')

  // Starting from two different colors tells a rejected value apart from a real black.
  return parsed === parse('#ffffff') ? parsed : null
}
const recolor = (original, slot) => {
  const color = cssColor(slot) && normalize(cssColor(slot))
  const alpha = /^rgba\(.*,\s*([\d.]+)\)$/.exec(original)?.[1]
  if (!color) return original
  if (!alpha) return color
  if (/^#[0-9a-f]{6}$/i.test(color)) return color + Math.round(alpha * 255).toString(16).padStart(2, '0')
  // A color that brings its own alpha keeps it; wide-gamut colors (oklch, lab) take the fill alpha in slash syntax.
  if (color.startsWith('rgba') || color.includes('/')) return color

  return color.replace(/\)$/, ` / ${alpha})`)
}

// Chartkick bundles its own Chart.js, so register on the copy it draws with, not on an import of chart.js.
Chartkick.adapters.find((adapter) => adapter.name === 'chartjs')?.library.register({
  id: 'avoCssChartColors',
  beforeUpdate(chart) {
    chart.data.datasets.forEach((dataset, datasetIndex) => {
      dataset.avoColors = dataset.avoColors || Object.fromEntries(COLOR_KEYS.map((key) => [key, dataset[key]]))

      Object.entries(dataset.avoColors).forEach(([key, original]) => {
        if (original === undefined) return

        dataset[key] = Array.isArray(original) ? original.map((color, index) => recolor(color, index)) : recolor(original, datasetIndex)
      })
    })
  },
})

// Picking a theme swaps the class on <html> without a visit, so redraw the charts already on the page.
new MutationObserver(() => {
  window.Chartkick?.eachChart((chart) => chart.getChartObject?.()?.update())
}).observe(document.documentElement, { attributeFilter: ['class'] })
