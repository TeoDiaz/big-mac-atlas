// Globe hook using globe.gl
// Lazy-loads globe.gl only when mounted to keep the initial bundle smaller.
//
// Race condition fix: `this.handleEvent` MUST be registered synchronously at the
// top of `mounted()` before any `await`, because the server pushes "update_globe"
// during the connected handle_params call which can fire before the async import
// resolves. We buffer incoming payloads in `this._pendingData` and apply them
// once the globe is fully initialized.

const METRIC_RANGES = {
  usd_raw: [-1.0, 0, 1.0],
  usd_adjusted: [-0.8, 0, 0.8],
  dollar_price: [1.0, 5.0, 10.0],
}

const COLOR_STOPS = [
  [29, 78, 216],   // blue-700  (most undervalued)
  [147, 197, 253], // blue-300
  [254, 249, 195], // yellow-100 (fair value)
  [249, 115, 22],  // orange-500
  [153, 27, 27],   // red-800   (most overvalued)
]

function lerp(a, b, t) {
  return a + (b - a) * t
}

function valueToColor(value, metric) {
  const range = METRIC_RANGES[metric] || [-1, 0, 1]
  const [low, mid, high] = range

  let t
  if (value <= mid) {
    t = (value - low) / (mid - low)
    t = Math.max(0, Math.min(1, t)) * 0.5
  } else {
    t = (value - mid) / (high - mid)
    t = 0.5 + Math.max(0, Math.min(1, t)) * 0.5
  }

  const stops = COLOR_STOPS
  const scaled = t * (stops.length - 1)
  const idx = Math.min(Math.floor(scaled), stops.length - 2)
  const frac = scaled - idx

  const [r1, g1, b1] = stops[idx]
  const [r2, g2, b2] = stops[idx + 1]

  const r = Math.round(lerp(r1, r2, frac))
  const g = Math.round(lerp(g1, g2, frac))
  const b = Math.round(lerp(b1, b2, frac))

  return `rgba(${r},${g},${b},0.85)`
}

function buildTooltip(point) {
  const valLabel = point.metric === "dollar_price"
    ? `$${point.dollar_price}`
    : `${(point.value * 100).toFixed(1)}%`

  return `
    <div style="font-family:system-ui;background:#1e293b;color:#f1f5f9;border-radius:8px;padding:10px 14px;font-size:13px;min-width:160px;box-shadow:0 4px 12px rgba(0,0,0,0.4)">
      <div style="font-weight:700;font-size:14px;margin-bottom:6px">${point.name}</div>
      <div style="color:#94a3b8;font-size:11px;margin-bottom:4px">${point.currency} · ${point.iso}</div>
      <div style="margin-top:6px">
        <span style="color:#94a3b8">Price (USD):</span>
        <span style="font-weight:600;margin-left:4px">$${point.dollar_price}</span>
      </div>
      <div>
        <span style="color:#94a3b8">Local:</span>
        <span style="font-weight:600;margin-left:4px">${point.local_price} ${point.currency}</span>
      </div>
      ${point.usd_raw != null ? `
        <div style="margin-top:6px;padding-top:6px;border-top:1px solid #334155">
          <span style="color:#94a3b8">Raw vs USD:</span>
          <span style="font-weight:600;margin-left:4px;color:${point.usd_raw > 0 ? '#f87171' : '#60a5fa'}">${(point.usd_raw * 100).toFixed(1)}%</span>
        </div>
      ` : ""}
      ${point.usd_adjusted != null ? `
        <div>
          <span style="color:#94a3b8">Adj. vs USD:</span>
          <span style="font-weight:600;margin-left:4px;color:${point.usd_adjusted > 0 ? '#f87171' : '#60a5fa'}">${(point.usd_adjusted * 100).toFixed(1)}%</span>
        </div>
      ` : ""}
    </div>
  `
}

export const GlobeHook = {
  mounted() {
    const container = this.el
    this._metric = "usd_raw"
    this._pointsMap = {}
    this._points = []
    this._globe = null

    // ── MUST be registered synchronously before any await ──────────────────
    // The server fires "update_globe" during handle_params on the connected
    // mount, which happens before the async globe.gl import resolves.
    // We store the payload and apply it once the globe is ready.
    this.handleEvent("update_globe", ({ points, metric }) => {
      this._metric = metric
      this._pointsMap = Object.fromEntries(points.map(p => [p.iso, p]))
      this._points = points
      if (this._globe) {
        // Globe already initialized — update immediately
        this._globe.polygonsData([...this._globe.polygonsData()])
      }
      // If globe is not yet ready, the data is in this._pointsMap and will be
      // applied at the end of the async init below.
    })
    // ───────────────────────────────────────────────────────────────────────

    this._initGlobe(container)
  },

  async _initGlobe(container) {
    const { default: Globe } = await import("globe.gl")

    const isDark = document.documentElement.dataset.theme === "dark" ||
      window.matchMedia("(prefers-color-scheme: dark)").matches

    this._globe = Globe()
      .width(container.offsetWidth)
      .height(container.offsetHeight)
      .backgroundColor(isDark ? "rgba(15,23,42,1)" : "rgba(241,245,249,1)")
      .globeImageUrl(
        isDark
          ? "//unpkg.com/three-globe/example/img/earth-dark.jpg"
          : "//unpkg.com/three-globe/example/img/earth-blue-marble.jpg"
      )
      .polygonCapColor(d => {
        const iso = d.properties.ADM0_A3
        const point = this._pointsMap[iso]
        if (!point) return isDark ? "rgba(30,41,59,0.6)" : "rgba(203,213,225,0.6)"
        return valueToColor(point.value, this._metric)
      })
      .polygonSideColor(() => isDark ? "rgba(30,41,59,0.2)" : "rgba(148,163,184,0.2)")
      .polygonStrokeColor(() => isDark ? "rgba(71,85,105,0.5)" : "rgba(148,163,184,0.5)")
      .polygonAltitude(d => {
        const iso = d.properties.ADM0_A3
        return this._pointsMap[iso] ? 0.006 : 0.001
      })
      .polygonLabel(d => {
        const iso = d.properties.ADM0_A3
        const point = this._pointsMap[iso]
        if (!point) return d.properties.ADMIN || d.properties.ADM0_A3
        return buildTooltip({ ...point, metric: this._metric })
      })
      .onPolygonClick(d => {
        const iso = d.properties.ADM0_A3
        if (iso && this._pointsMap[iso]) {
          this.pushEvent("select_country", { iso })
        }
      })
      .onPolygonHover(d => {
        container.style.cursor = d ? "pointer" : "default"
      })

    // Mount the globe canvas into the container
    this._globe(container)

    // Load GeoJSON country polygons, then apply any buffered data
    fetch("/geo/countries.geojson")
      .then(r => r.json())
      .then(geo => {
        this._globe.polygonsData(geo.features)
        // Apply data that arrived before the globe was ready
        if (Object.keys(this._pointsMap).length > 0) {
          this._globe.polygonsData([...this._globe.polygonsData()])
        }
      })

    // Resize observer
    this._resizeObserver = new ResizeObserver(() => {
      this._globe.width(container.offsetWidth).height(container.offsetHeight)
    })
    this._resizeObserver.observe(container)

    // Theme change listener
    window.addEventListener("phx:set-theme", () => {
      const dark = document.documentElement.dataset.theme === "dark"
      this._globe
        .backgroundColor(dark ? "rgba(15,23,42,1)" : "rgba(241,245,249,1)")
        .globeImageUrl(
          dark
            ? "//unpkg.com/three-globe/example/img/earth-dark.jpg"
            : "//unpkg.com/three-globe/example/img/earth-blue-marble.jpg"
        )
    })

    // Tell the server the hook is fully ready so it can re-push data if needed
    this.pushEvent("globe_hook_ready", {})
  },

  destroyed() {
    this._resizeObserver?.disconnect()
    this._globe?._destructor?.()
  }
}
