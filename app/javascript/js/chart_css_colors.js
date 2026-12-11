import Chartkick from 'chartkick'

// A theme sets --chart-color-1..10 in CSS. A canvas cannot read var(), so resolve them each time a chart draws and
// keep the Ruby colors for any slot the theme leaves unset. Ten slots, cycled the way chart_color cycles them.
const cssColor = (index) => getComputedStyle(document.documentElement).getPropertyValue(`--chart-color-${(index % 10) + 1}`).trim()

// Chartkick bundles its own Chart.js, so register on the copy it draws with, not on an import of chart.js.
Chartkick.adapters.find((adapter) => adapter.name === 'chartjs')?.library.register({
  id: 'avoCssChartColors',
  beforeUpdate(chart) {
    chart.data.datasets.forEach((dataset) => {
      if (!Array.isArray(dataset.backgroundColor)) return

      dataset.avoColors = dataset.avoColors || [...dataset.backgroundColor]
      dataset.backgroundColor = dataset.avoColors.map((color, index) => cssColor(index) || color)
    })
  },
})

// Picking a theme swaps the class on <html> without a visit, so redraw the charts already on the page.
new MutationObserver(() => {
  window.Chartkick?.eachChart((chart) => chart.getChartObject?.()?.update())
}).observe(document.documentElement, { attributeFilter: ['class'] })
