// ECharts hook for time-series charts and comparison charts.
// A single hook handles both country detail charts and the compare page
// by reading the event payload structure:
//   - Single country: { series: [{date, value, dollar_price}], metric }
//   - Compare mode:   { compare: true, series_a: {name, data}, series_b: {name, data} }

import * as echarts from "echarts/core"
import { LineChart, BarChart } from "echarts/charts"
import {
  GridComponent,
  TooltipComponent,
  LegendComponent,
  DataZoomComponent,
  MarkLineComponent,
  AxisPointerComponent
} from "echarts/components"
import { CanvasRenderer } from "echarts/renderers"

echarts.use([
  LineChart,
  BarChart,
  GridComponent,
  TooltipComponent,
  LegendComponent,
  DataZoomComponent,
  MarkLineComponent,
  AxisPointerComponent,
  CanvasRenderer
])

function isDark() {
  return document.documentElement.dataset.theme === "dark"
}

function themeColors() {
  const dark = isDark()
  return {
    textColor: dark ? "#94a3b8" : "#64748b",
    lineColor: dark ? "#334155" : "#e2e8f0",
    bgColor: "transparent",
    primary: "#f97316",
    secondary: "#60a5fa",
    tooltip: {
      bg: dark ? "#1e293b" : "#f8fafc",
      border: dark ? "#334155" : "#e2e8f0",
      text: dark ? "#f1f5f9" : "#0f172a"
    }
  }
}

function metricLabel(metric) {
  const labels = {
    dollar_price: "Price (USD)",
    usd_raw: "Raw Index vs USD",
    usd_adjusted: "Adjusted Index vs USD"
  }
  return labels[metric] || metric
}

function buildSingleOption(seriesData, metric) {
  const c = themeColors()
  const isPrice = metric === "dollar_price"

  const dates = seriesData.map(d => d.date)
  const values = seriesData.map(d => isPrice ? d.dollar_price : d.value)

  return {
    backgroundColor: c.bgColor,
    textStyle: { color: c.textColor, fontFamily: "system-ui, sans-serif" },
    animation: true,
    animationDuration: 400,
    grid: { left: 48, right: 16, top: 16, bottom: 40 },
    tooltip: {
      trigger: "axis",
      backgroundColor: c.tooltip.bg,
      borderColor: c.tooltip.border,
      textStyle: { color: c.tooltip.text },
      formatter(params) {
        const p = params[0]
        const val = isPrice ? `$${p.value}` : `${(p.value * 100).toFixed(1)}%`
        return `
          <div style="font-size:12px">
            <div style="margin-bottom:4px;color:${c.textColor}">${p.name}</div>
            <div style="font-weight:600">${val}</div>
          </div>
        `
      }
    },
    xAxis: {
      type: "category",
      data: dates,
      axisLine: { lineStyle: { color: c.lineColor } },
      axisTick: { show: false },
      axisLabel: {
        color: c.textColor,
        fontSize: 10,
        formatter(val) { return val.substring(0, 7) }
      }
    },
    yAxis: {
      type: "value",
      splitLine: { lineStyle: { color: c.lineColor, type: "dashed" } },
      axisLabel: {
        color: c.textColor,
        fontSize: 10,
        formatter(val) { return isPrice ? `$${val}` : `${(val * 100).toFixed(0)}%` }
      }
    },
    series: [{
      name: metricLabel(metric),
      type: "line",
      data: values,
      smooth: true,
      symbol: "circle",
      symbolSize: 4,
      lineStyle: { color: c.primary, width: 2 },
      itemStyle: { color: c.primary },
      areaStyle: {
        color: {
          type: "linear",
          x: 0, y: 0, x2: 0, y2: 1,
          colorStops: [
            { offset: 0, color: c.primary.replace(")", ", 0.2)").replace("rgb", "rgba") },
            { offset: 1, color: "transparent" }
          ]
        }
      },
      markLine: !isPrice ? {
        silent: true,
        symbol: "none",
        data: [{ yAxis: 0, lineStyle: { color: c.lineColor, type: "solid", width: 1 } }],
        label: { show: false }
      } : undefined
    }]
  }
}

function buildCompareOption(seriesA, seriesB) {
  const c = themeColors()

  const allDates = [
    ...seriesA.data.map(d => d[0]),
    ...seriesB.data.map(d => d[0])
  ]
  const uniqueDates = [...new Set(allDates)].sort()

  function toMap(series) {
    return Object.fromEntries(series.data.map(d => [d[0], d[1]]))
  }

  const mapA = toMap(seriesA)
  const mapB = toMap(seriesB)

  return {
    backgroundColor: c.bgColor,
    textStyle: { color: c.textColor, fontFamily: "system-ui, sans-serif" },
    animation: true,
    animationDuration: 400,
    legend: {
      data: [seriesA.name, seriesB.name],
      textStyle: { color: c.textColor },
      bottom: 0
    },
    grid: { left: 48, right: 16, top: 16, bottom: 48 },
    tooltip: {
      trigger: "axis",
      backgroundColor: c.tooltip.bg,
      borderColor: c.tooltip.border,
      textStyle: { color: c.tooltip.text }
    },
    dataZoom: [{ type: "inside" }],
    xAxis: {
      type: "category",
      data: uniqueDates,
      axisLine: { lineStyle: { color: c.lineColor } },
      axisTick: { show: false },
      axisLabel: {
        color: c.textColor,
        fontSize: 10,
        formatter(val) { return val.substring(0, 7) }
      }
    },
    yAxis: {
      type: "value",
      splitLine: { lineStyle: { color: c.lineColor, type: "dashed" } },
      axisLabel: {
        color: c.textColor,
        fontSize: 10,
        formatter(val) { return `$${val}` }
      }
    },
    series: [
      {
        name: seriesA.name,
        type: "line",
        data: uniqueDates.map(d => mapA[d] ?? null),
        smooth: true,
        connectNulls: true,
        symbol: "circle",
        symbolSize: 4,
        lineStyle: { color: c.primary, width: 2 },
        itemStyle: { color: c.primary }
      },
      {
        name: seriesB.name,
        type: "line",
        data: uniqueDates.map(d => mapB[d] ?? null),
        smooth: true,
        connectNulls: true,
        symbol: "circle",
        symbolSize: 4,
        lineStyle: { color: c.secondary, width: 2 },
        itemStyle: { color: c.secondary }
      }
    ]
  }
}

export const EChartsHook = {
  mounted() {
    const theme = isDark() ? "dark" : undefined
    this._chart = echarts.init(this.el, theme, { renderer: "canvas" })
    this._ready = true

    // Register before any await — apply buffered payload if it arrived early.
    this.handleEvent("update_chart", payload => {
      this._applyPayload(payload)
    })

    // Apply any payload that arrived before mounted() ran.
    if (this._pendingPayload) {
      this._applyPayload(this._pendingPayload)
      this._pendingPayload = null
    }

    // Signal server that hook is ready so it can re-push current data.
    this.pushEvent("chart_hook_ready", {})

    this._resizeObserver = new ResizeObserver(() => {
      this._chart.resize()
    })
    this._resizeObserver.observe(this.el)

    window.addEventListener("phx:set-theme", () => {
      this._chart.dispose()
      const newTheme = isDark() ? "dark" : undefined
      this._chart = echarts.init(this.el, newTheme, { renderer: "canvas" })
      if (this._lastPayload) this._applyPayload(this._lastPayload)
    })
  },

  _applyPayload(payload) {
    this._lastPayload = payload
    if (!this._chart) {
      this._pendingPayload = payload
      return
    }
    if (payload.compare) {
      this._chart.setOption(buildCompareOption(payload.series_a, payload.series_b), { notMerge: true })
    } else {
      this._chart.setOption(buildSingleOption(payload.series, payload.metric), { notMerge: true })
    }
  },

  destroyed() {
    this._resizeObserver?.disconnect()
    this._chart?.dispose()
  }
}
