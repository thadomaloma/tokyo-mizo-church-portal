import { Controller } from "@hotwired/stimulus"
import "Chart.bundle"

// Finance charts drawn with Chart.js, styled to the app's design system and
// the dataviz rules: thin marks, hairline grid, text in ink (never the
// series colour), one shared tooltip with the value first, a crosshair on
// line charts, and a direct label only at the end of each line.
//
// data-finance-chart-config-value = { type: "bar"|"line", labels: [...],
//   series: [{ label, color, values, area, order, endLabel }], endLabels: true|false }
// Lower `order` draws on top; `endLabel: false` skips a context series.
// Series colours may be CSS variables ("var(--chart-income)"); they and the
// ink, grid and surface colours are read from the current theme, and the
// chart redraws when the theme changes.
const FONT = "Inter, ui-sans-serif, system-ui, sans-serif"

const yen = (value) => `¥${Math.round(value).toLocaleString("en-US")}`
const compactYen = (value) => {
  const abs = Math.abs(value)
  if (abs >= 1_000_000) return `¥${(value / 1_000_000).toFixed(abs >= 10_000_000 ? 0 : 1)}M`
  if (abs >= 1_000) return `¥${Math.round(value / 1_000)}k`
  return `¥${value}`
}

const token = (name) => getComputedStyle(document.documentElement).getPropertyValue(name).trim()
const resolveColor = (color) => color.replace(/^var\((--[\w-]+)\)$/, (_, name) => token(name))
const themeColors = () => ({
  ink: token("--ink"),
  muted: token("--ink-muted"),
  grid: token("--line"),
  axis: token("--line-strong"),
  surface: token("--surface")
})

const hexToRgba = (hex, alpha) => {
  const value = parseInt(hex.replace("#", ""), 16)
  return `rgba(${(value >> 16) & 255}, ${(value >> 8) & 255}, ${value & 255}, ${alpha})`
}

// Vertical hairline that follows the hovered X on line charts.
const crosshair = {
  id: "financeCrosshair",
  afterDatasetsDraw(chart, _args, options) {
    const active = chart.tooltip?.getActiveElements?.() || []
    if (chart.config.type !== "line" || active.length === 0) return

    const { ctx, chartArea } = chart
    const x = active[0].element.x
    ctx.save()
    ctx.strokeStyle = options.color
    ctx.lineWidth = 1
    ctx.beginPath()
    ctx.moveTo(x, chartArea.top)
    ctx.lineTo(x, chartArea.bottom)
    ctx.stroke()
    ctx.restore()
  }
}

// Value label at the last point of each line, in ink, never series colour.
const endLabels = {
  id: "financeEndLabels",
  afterDatasetsDraw(chart, _args, options) {
    if (!options.enabled) return

    const { ctx } = chart
    ctx.save()
    ctx.font = `600 12px ${FONT}`
    ctx.fillStyle = options.ink
    ctx.textBaseline = "middle"

    chart.data.datasets.forEach((dataset, index) => {
      const meta = chart.getDatasetMeta(index)
      if (meta.hidden || dataset.endLabel === false) return

      const lastIndex = dataset.data.findLastIndex((value) => value !== null && value !== undefined)
      if (lastIndex < 0) return

      const point = meta.data[lastIndex]
      const text = yen(dataset.data[lastIndex])
      const width = ctx.measureText(text).width
      const roomRight = point.x + 8 + width <= chart.chartArea.right
      // Beside the last point when there is room, otherwise just above it;
      // a surface-coloured halo keeps it readable over other lines.
      const x = roomRight ? point.x + 8 : Math.min(point.x - width / 2, chart.chartArea.right - width)
      const y = roomRight ? point.y : point.y - 14
      ctx.lineWidth = 4
      ctx.strokeStyle = options.halo
      ctx.strokeText(text, x, y)
      ctx.fillText(text, x, y)
    })
    ctx.restore()
  }
}

// Motion: bars grow up from the axis one month after another, and lines draw
// themselves left to right, point by point. Charts wait until they scroll
// into view, so the motion is seen; reduced motion draws them at once.
const reducedMotion = () => window.matchMedia("(prefers-reduced-motion: reduce)").matches

const barAnimation = {
  duration: 900,
  easing: "easeOutQuart",
  delay: (context) => (context.type === "data" && context.mode === "default" ? context.dataIndex * 70 + context.datasetIndex * 30 : 0)
}

const lineAnimation = (pointCount) => {
  const step = 1100 / Math.max(pointCount, 1)
  const delay = (key) => (context) => {
    if (context.type !== "data" || context[key]) return 0
    context[key] = true
    return context.index * step
  }
  // Each point starts where the previous one sits, so the line unrolls.
  const previousY = (context) => {
    if (context.index === 0) return context.chart.scales.y.getPixelForValue(0)
    return context.chart.getDatasetMeta(context.datasetIndex).data[context.index - 1].getProps(["y"], true).y
  }

  return {
    x: { type: "number", easing: "linear", duration: step, from: NaN, delay: delay("xStarted") },
    y: { type: "number", easing: "linear", duration: step, from: previousY, delay: delay("yStarted") }
  }
}

// Area under a line fades from the series colour down to nothing.
const areaGradient = (color) => (context) => {
  const { ctx, chartArea } = context.chart
  if (!chartArea) return hexToRgba(color, 0.1)

  const gradient = ctx.createLinearGradient(0, chartArea.top, 0, chartArea.bottom)
  gradient.addColorStop(0, hexToRgba(color, 0.22))
  gradient.addColorStop(1, hexToRgba(color, 0))
  return gradient
}

export default class extends Controller {
  static values = { config: Object }
  static targets = ["canvas"]

  connect() {
    if (!window.Chart) return

    this.observer = new IntersectionObserver((entries) => {
      if (!entries.some((entry) => entry.isIntersecting)) return
      this.observer.disconnect()
      this.chart = new window.Chart(this.canvasTarget, this.buildConfig())
    }, { threshold: 0.25 })
    this.observer.observe(this.element)

    this.redraw = this.redraw.bind(this)
    window.addEventListener("theme:change", this.redraw)
  }

  disconnect() {
    window.removeEventListener("theme:change", this.redraw)
    this.observer?.disconnect()
    this.chart?.destroy()
  }

  // New theme colours, drawn at once: the entrance motion has been seen.
  redraw() {
    if (!this.chart) return

    this.chart.destroy()
    this.chart = new window.Chart(this.canvasTarget, this.buildConfig({ animate: false }))
  }

  animation(isLine, labels, animate) {
    if (!animate || reducedMotion()) return false
    return isLine ? lineAnimation(labels.length) : barAnimation
  }

  buildConfig({ animate = true } = {}) {
    const { type, labels, series, endLabels: showEndLabels } = this.configValue
    const isLine = type === "line"
    const colors = themeColors()

    return {
      type,
      data: {
        labels,
        datasets: series.map((item) => this.dataset({ ...item, color: resolveColor(item.color) }, isLine, colors))
      },
      options: {
        responsive: true,
        maintainAspectRatio: false,
        animation: this.animation(isLine, labels, animate),
        transitions: { active: { animation: { duration: 150 } } },
        layout: { padding: { right: showEndLabels ? 72 : 4, top: 8 } },
        interaction: { mode: "index", intersect: false },
        plugins: {
          legend: { display: false },
          financeEndLabels: { enabled: Boolean(showEndLabels), ink: colors.ink, halo: colors.surface },
          financeCrosshair: { color: colors.axis },
          tooltip: {
            backgroundColor: colors.surface,
            borderColor: colors.grid,
            borderWidth: 1,
            titleColor: colors.muted,
            bodyColor: colors.ink,
            titleFont: { family: FONT, size: 12, weight: "500" },
            bodyFont: { family: FONT, size: 13, weight: "600" },
            padding: 12,
            boxWidth: 12,
            boxHeight: 2,
            boxPadding: 6,
            usePointStyle: false,
            filter: (item) => item.raw !== null && item.raw !== undefined,
            callbacks: {
              title: (items) => (this.configValue.tooltipTitlePrefix || "") + (items[0]?.label ?? ""),
              label: (item) => `${yen(item.raw)}  ${item.dataset.label}`,
              labelColor: (item) => ({ borderColor: item.dataset.borderColor, backgroundColor: item.dataset.borderColor, borderWidth: 0 })
            }
          }
        },
        scales: {
          x: {
            grid: { display: false },
            border: { color: colors.axis },
            ticks: {
              color: colors.muted,
              font: { family: FONT, size: 12 },
              maxRotation: 0,
              autoSkip: true,
              maxTicksLimit: isLine ? 8 : 12
            }
          },
          y: {
            beginAtZero: true,
            grid: { color: colors.grid, lineWidth: 1, drawTicks: false },
            border: { display: false },
            ticks: { color: colors.muted, font: { family: FONT, size: 12 }, padding: 8, maxTicksLimit: 5, callback: compactYen }
          }
        }
      },
      plugins: [ crosshair, endLabels ]
    }
  }

  dataset(item, isLine, colors) {
    if (isLine) {
      return {
        label: item.label,
        data: item.values,
        order: item.order ?? 0,
        endLabel: item.endLabel !== false,
        borderColor: item.color,
        backgroundColor: item.area ? areaGradient(item.color) : item.color,
        fill: item.area ? "origin" : false,
        borderWidth: 2,
        borderCapStyle: "round",
        borderJoinStyle: "round",
        tension: 0,
        spanGaps: false,
        pointRadius: 0,
        pointHoverRadius: 5,
        pointHoverBorderWidth: 2,
        pointHoverBorderColor: colors.surface,
        pointHoverBackgroundColor: item.color
      }
    }

    return {
      label: item.label,
      data: item.values,
      backgroundColor: item.color,
      hoverBackgroundColor: hexToRgba(item.color, 0.8),
      borderWidth: 0,
      borderRadius: { topLeft: 5, topRight: 5 },
      borderSkipped: "start",
      maxBarThickness: 24,
      categoryPercentage: 0.6,
      barPercentage: 0.92
    }
  }
}
