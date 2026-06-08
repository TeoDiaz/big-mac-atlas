// MapLibre GL hook for 2D choropleth world map
//
// handleEvent is registered synchronously at the top of mounted() to avoid
// missing the initial "update_globe" push that fires during handle_params.
// If the style is not yet loaded when data arrives, the update is deferred via
// the map's "load" event.

import maplibregl from "maplibre-gl"
import "maplibre-gl/dist/maplibre-gl.css"

export const MapLibreHook = {
  mounted() {
    const container = this.el
    const isDark = document.documentElement.dataset.theme === "dark"

    this._metric = "usd_raw"
    this._pointsMap = {}
    this._pendingPoints = null
    this._pendingMetric = null

    // ── Register synchronously before map init ──────────────────────────────
    this.handleEvent("update_globe", ({ points, metric }) => {
      this._metric = metric
      this._pointsMap = Object.fromEntries(points.map(p => [p.iso, p]))

      if (!this._map.isStyleLoaded()) {
        // Store for when the style finishes loading
        this._pendingPoints = points
        this._pendingMetric = metric
        return
      }

      this._updateMapData(points, metric)
    })
    // ────────────────────────────────────────────────────────────────────────

    this._map = new maplibregl.Map({
      container,
      style: isDark
        ? "https://basemaps.cartocdn.com/gl/dark-matter-nolabels-gl-style/style.json"
        : "https://basemaps.cartocdn.com/gl/positron-nolabels-gl-style/style.json",
      center: [0, 20],
      zoom: 1.4,
      attributionControl: false
    })

    this._map.addControl(new maplibregl.NavigationControl(), "top-right")
    this._map.addControl(
      new maplibregl.AttributionControl({ compact: true }),
      "bottom-right"
    )

    this._popup = new maplibregl.Popup({ closeButton: false, closeOnClick: false })

    this._map.on("load", () => {
      this._map.addSource("countries", {
        type: "geojson",
        data: "/geo/countries.geojson",
        generateId: true
      })

      this._map.addLayer({
        id: "countries-fill",
        type: "fill",
        source: "countries",
        paint: {
          "fill-color": isDark ? "#1e293b" : "#cbd5e1",
          "fill-opacity": 0.6
        }
      })

      this._map.addLayer({
        id: "countries-border",
        type: "line",
        source: "countries",
        paint: {
          "line-color": isDark ? "#334155" : "#94a3b8",
          "line-width": 0.5
        }
      })

      this._map.addLayer({
        id: "countries-hover",
        type: "fill",
        source: "countries",
        paint: {
          "fill-color": "#ffffff",
          "fill-opacity": [
            "case",
            ["boolean", ["feature-state", "hover"], false],
            0.15,
            0
          ]
        }
      })

      // Apply any data that arrived before the style finished loading
      if (this._pendingPoints) {
        this._updateMapData(this._pendingPoints, this._pendingMetric)
        this._pendingPoints = null
        this._pendingMetric = null
      }

      // Tell server the hook is ready so it re-sends current data
      this.pushEvent("map_hook_ready", {})
    })

    // Hover interactions
    let hoveredId = null

    this._map.on("mousemove", "countries-fill", e => {
      if (!e.features.length) return

      if (hoveredId !== null) {
        this._map.setFeatureState({ source: "countries", id: hoveredId }, { hover: false })
      }
      hoveredId = e.features[0].id
      this._map.setFeatureState({ source: "countries", id: hoveredId }, { hover: true })

      const iso = e.features[0].properties.ADM0_A3
      const point = this._pointsMap[iso]
      if (point) {
        this._popup
          .setLngLat(e.lngLat)
          .setHTML(`
            <div style="font-family:system-ui;font-size:13px">
              <div style="font-weight:700">${point.name}</div>
              <div style="color:#64748b">$${point.dollar_price}</div>
            </div>
          `)
          .addTo(this._map)
      }
    })

    this._map.on("mouseleave", "countries-fill", () => {
      if (hoveredId !== null) {
        this._map.setFeatureState({ source: "countries", id: hoveredId }, { hover: false })
      }
      hoveredId = null
      this._popup.remove()
    })

    this._map.on("click", "countries-fill", e => {
      const iso = e.features[0]?.properties?.ADM0_A3
      if (iso && this._pointsMap[iso]) {
        this.pushEvent("select_country", { iso })
      }
    })
  },

  _updateMapData(points, metric) {
    const source = this._map.getSource("countries")
    if (!source) return

    fetch("/geo/countries.geojson")
      .then(r => r.json())
      .then(geo => {
        const pointsMap = Object.fromEntries(points.map(p => [p.iso, p]))

        geo.features = geo.features.map(f => {
          const point = pointsMap[f.properties.ADM0_A3]
          if (point) f.properties = { ...f.properties, metric_value: point.value }
          return f
        })

        source.setData(geo)

        const dark = document.documentElement.dataset.theme === "dark"
        const fallback = dark ? "#1e293b" : "#cbd5e1"

        const colorExpr = metric === "dollar_price"
          ? ["interpolate", ["linear"], ["get", "metric_value"],
              1.5, "#1d4ed8", 3.0, "#93c5fd", 5.0, "#fef9c3", 7.0, "#f97316", 9.0, "#991b1b"]
          : ["interpolate", ["linear"], ["get", "metric_value"],
              -0.8, "#1d4ed8", -0.4, "#93c5fd", 0.0, "#fef9c3", 0.4, "#f97316", 0.8, "#991b1b"]

        this._map.setPaintProperty("countries-fill", "fill-color", [
          "case", ["has", "metric_value"], colorExpr, fallback
        ])
        this._map.setPaintProperty("countries-fill", "fill-opacity", [
          "case", ["has", "metric_value"], 0.8, 0.4
        ])
      })
  },

  destroyed() {
    this._map?.remove()
  }
}
