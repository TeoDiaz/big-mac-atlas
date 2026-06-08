defmodule BigMacAtlasWeb.ExplorerLive do
  use BigMacAtlasWeb, :live_view

  alias BigMacAtlas.{DataStore, Entry, Insights}

  @metrics [
    %{
      key: "usd_raw",
      label: "Raw Index (vs USD)",
      description: "Over/undervaluation vs USD with no income adjustment"
    },
    %{
      key: "usd_adjusted",
      label: "Adjusted Index (vs USD)",
      description: "GDP-adjusted valuation — controls for income level"
    },
    %{
      key: "dollar_price",
      label: "Price (USD)",
      description: "Local Big Mac price converted to US dollars"
    }
  ]

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Big Mac Atlas — Explorer")
     |> assign(:metrics, @metrics)
     |> assign(:loading, !DataStore.loaded?())
     |> assign(:selected_country, nil)
     |> assign(:show_drawer, false)
     |> assign(:playback_active, false)
     |> assign(:playback_ref, nil)
     |> assign(:view_mode, :globe)
     |> assign_async(:country_history, fn -> {:ok, %{country_history: []}} end)
     |> stream_configure(:rankings,
       dom_id: fn %{rank: rank, entry: e} -> "ranking-#{rank}-#{e.iso_a3}" end
     )}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    metric = Map.get(params, "metric", "usd_raw")
    date_str = Map.get(params, "date", nil)

    dates = DataStore.dates()
    current_date = resolve_date(date_str, dates)

    entries =
      if current_date, do: DataStore.entries_for_date(Date.to_iso8601(current_date)), else: []

    rankings = Insights.rankings_by_price(entries)
    insights = Insights.summary(entries)

    socket =
      socket
      |> assign(:metric, metric)
      |> assign(:current_date, current_date)
      |> assign(:dates, dates)
      |> assign(:date_index, date_index(current_date, dates))
      |> assign(:entries, entries)
      |> assign(:insights, insights)
      |> stream(:rankings, rankings, reset: true)
      |> push_globe_update(entries, metric)

    {:noreply, socket}
  end

  @impl true
  def handle_event("set_metric", %{"metric" => metric}, socket) do
    {:noreply,
     push_patch(socket,
       to:
         ~p"/?#{%{metric: metric, date: socket.assigns.current_date && Date.to_iso8601(socket.assigns.current_date)}}"
     )}
  end

  def handle_event("set_date", %{"index" => index_str}, socket) do
    index = String.to_integer(index_str)
    date = Enum.at(socket.assigns.dates, index)

    if date do
      {:noreply,
       push_patch(socket,
         to: ~p"/?#{%{metric: socket.assigns.metric, date: Date.to_iso8601(date)}}"
       )}
    else
      {:noreply, socket}
    end
  end

  def handle_event("select_country", %{"iso" => iso_a3}, socket) do
    current_entry =
      Enum.find(socket.assigns.entries, fn e -> e.iso_a3 == iso_a3 end)

    socket =
      socket
      |> assign(:selected_country, current_entry)
      |> assign(:show_drawer, true)
      |> assign_async(:country_history, fn ->
        history = DataStore.history_for(iso_a3)
        {:ok, %{country_history: history}}
      end)

    {:noreply, socket}
  end

  def handle_event("close_drawer", _, socket) do
    {:noreply, assign(socket, show_drawer: false, selected_country: nil)}
  end

  def handle_event("set_view", %{"view" => view}, socket) do
    view_mode = if view == "map", do: :map, else: :globe
    {:noreply, assign(socket, view_mode: view_mode)}
  end

  def handle_event("globe_hook_ready", _, socket) do
    {:noreply, push_globe_update(socket, socket.assigns.entries, socket.assigns.metric)}
  end

  def handle_event("map_hook_ready", _, socket) do
    {:noreply, push_globe_update(socket, socket.assigns.entries, socket.assigns.metric)}
  end

  def handle_event("chart_hook_ready", _, socket) do
    case socket.assigns.country_history do
      %{ok?: true, result: history} ->
        {:noreply, push_chart_update(socket, history, socket.assigns.metric)}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("toggle_playback", _, socket) do
    if socket.assigns.playback_active do
      if socket.assigns.playback_ref do
        Process.cancel_timer(socket.assigns.playback_ref)
      end

      {:noreply, assign(socket, playback_active: false, playback_ref: nil)}
    else
      ref = Process.send_after(self(), :advance_date, 800)
      {:noreply, assign(socket, playback_active: true, playback_ref: ref)}
    end
  end

  def handle_event(event, _params, socket) do
    require Logger
    Logger.debug("[ExplorerLive] Unhandled event: #{inspect(event)}")
    {:noreply, socket}
  end

  @impl true
  def handle_info(:advance_date, socket) do
    if socket.assigns.playback_active do
      next_index = socket.assigns.date_index + 1
      dates = socket.assigns.dates

      if next_index < length(dates) do
        ref = Process.send_after(self(), :advance_date, 800)
        next_date = Enum.at(dates, next_index)

        {:noreply,
         socket
         |> assign(:playback_ref, ref)
         |> push_patch(
           to: ~p"/?#{%{metric: socket.assigns.metric, date: Date.to_iso8601(next_date)}}"
         )}
      else
        {:noreply, assign(socket, playback_active: false, playback_ref: nil)}
      end
    else
      {:noreply, socket}
    end
  end

  @impl true
  def handle_info({:async_result, {:ok, %{country_history: history}}}, socket) do
    socket = push_chart_update(socket, history, socket.assigns.metric)
    {:noreply, socket}
  end

  def handle_info({:async_result, _}, socket), do: {:noreply, socket}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} full_bleed={true}>
      <div class="flex flex-col h-[calc(100vh-4rem)]">
        <%!-- Top toolbar --%>
        <div class="flex items-center gap-4 px-4 py-3 border-b border-base-300 bg-base-100 flex-wrap">
          <%!-- Metric selector --%>
          <div class="flex gap-1 bg-base-200 p-1 rounded-lg">
            <%= for metric <- @metrics do %>
              <button
                id={"metric-btn-#{metric.key}"}
                phx-click="set_metric"
                phx-value-metric={metric.key}
                class={[
                  "px-3 py-1.5 rounded-md text-sm font-medium transition-all duration-150",
                  if(@metric == metric.key,
                    do: "bg-primary text-primary-content shadow-sm",
                    else: "text-base-content/70 hover:text-base-content hover:bg-base-300"
                  )
                ]}
                title={metric.description}
              >
                {metric.label}
              </button>
            <% end %>
          </div>

          <%!-- Date display --%>
          <div class="text-sm font-semibold text-base-content/80 min-w-24">
            <%= if @current_date do %>
              {Calendar.strftime(@current_date, "%b %Y")}
            <% else %>
              Loading...
            <% end %>
          </div>

          <%!-- Playback controls --%>
          <div class="flex items-center gap-2">
            <button
              id="playback-btn"
              phx-click="toggle_playback"
              class={[
                "btn btn-sm gap-1",
                if(@playback_active, do: "btn-warning", else: "btn-primary")
              ]}
            >
              <%= if @playback_active do %>
                <.icon name="hero-pause-solid" class="w-4 h-4" /> Pause
              <% else %>
                <.icon name="hero-play-solid" class="w-4 h-4" /> Play
              <% end %>
            </button>
          </div>

          <%!-- Time slider --%>
          <div class="flex-1 min-w-48">
            <input
              id="date-slider"
              type="range"
              min="0"
              max={max(length(@dates) - 1, 0)}
              value={@date_index}
              phx-change="set_date"
              phx-value-index={@date_index}
              class="range range-primary range-sm w-full"
              style="--range-thumb-size: 1rem;"
            />
          </div>

          <%!-- Entry count badge --%>
          <div class="badge badge-ghost text-xs">
            {@insights.entry_count} countries
          </div>

          <%!-- View mode toggle --%>
          <div class="flex gap-1 bg-base-200 p-1 rounded-lg ml-auto">
            <button
              id="view-globe-btn"
              phx-click="set_view"
              phx-value-view="globe"
              class={[
                "px-3 py-1.5 rounded-md text-sm font-medium transition-all duration-150 flex items-center gap-1",
                if(@view_mode == :globe,
                  do: "bg-primary text-primary-content shadow-sm",
                  else: "text-base-content/70 hover:text-base-content hover:bg-base-300"
                )
              ]}
            >
              <.icon name="hero-globe-alt-micro" class="w-4 h-4" /> Globe
            </button>
            <button
              id="view-map-btn"
              phx-click="set_view"
              phx-value-view="map"
              class={[
                "px-3 py-1.5 rounded-md text-sm font-medium transition-all duration-150 flex items-center gap-1",
                if(@view_mode == :map,
                  do: "bg-primary text-primary-content shadow-sm",
                  else: "text-base-content/70 hover:text-base-content hover:bg-base-300"
                )
              ]}
            >
              <.icon name="hero-map-micro" class="w-4 h-4" /> Map
            </button>
          </div>
        </div>

        <%!-- Main content: globe + sidebar --%>
        <div class="flex flex-1 overflow-hidden">
          <%!-- Globe/Map container (phx-update=ignore so JS libs own this DOM) --%>
          <div class="relative flex-1">
            <%= if @view_mode == :globe do %>
              <div
                id="globe-container"
                phx-hook="GlobeHook"
                phx-update="ignore"
                class="w-full h-full"
              />
            <% else %>
              <div
                id="map-container"
                phx-hook="MapLibreHook"
                phx-update="ignore"
                class="w-full h-full"
              />
            <% end %>

            <%!-- Color legend --%>
            <div class="absolute bottom-4 left-4 bg-base-100/90 backdrop-blur rounded-xl p-3 shadow-lg text-xs space-y-1.5">
              <div class="font-semibold text-base-content/80">
                <%= case @metric do %>
                  <% "dollar_price" -> %>
                    Price (USD)
                  <% "usd_raw" -> %>
                    Raw vs USD
                  <% _ -> %>
                    Adjusted vs USD
                <% end %>
              </div>
              <div class="flex items-center gap-2">
                <div
                  class="w-24 h-3 rounded-full"
                  style="background: linear-gradient(to right, #1d4ed8, #93c5fd, #fef9c3, #f97316, #991b1b)"
                >
                </div>
              </div>
              <div class="flex justify-between w-24 text-base-content/60">
                <span>Under</span>
                <span>Fair</span>
                <span>Over</span>
              </div>
            </div>

            <%!-- Insight cards --%>
            <div class="absolute top-4 left-4 flex flex-col gap-2 max-w-xs">
              <%= if @insights.most_expensive do %>
                <div class="bg-base-100/90 backdrop-blur rounded-xl px-3 py-2 shadow text-xs">
                  <span class="text-base-content/50">Most expensive</span>
                  <div class="font-semibold text-base-content">
                    {@insights.most_expensive.name}
                    <span class="text-primary font-bold ml-1">
                      ${Float.round(@insights.most_expensive.dollar_price, 2)}
                    </span>
                  </div>
                </div>
              <% end %>
              <%= if @insights.cheapest do %>
                <div class="bg-base-100/90 backdrop-blur rounded-xl px-3 py-2 shadow text-xs">
                  <span class="text-base-content/50">Cheapest</span>
                  <div class="font-semibold text-base-content">
                    {@insights.cheapest.name}
                    <span class="text-success font-bold ml-1">
                      ${Float.round(@insights.cheapest.dollar_price, 2)}
                    </span>
                  </div>
                </div>
              <% end %>
              <%= if @insights.most_overvalued do %>
                <div class="bg-base-100/90 backdrop-blur rounded-xl px-3 py-2 shadow text-xs">
                  <span class="text-base-content/50">Most overvalued</span>
                  <div class="font-semibold text-base-content">
                    {@insights.most_overvalued.name}
                    <span class="text-error font-bold ml-1">
                      {Insights.format_valuation(@insights.most_overvalued.usd_adjusted)}
                    </span>
                  </div>
                </div>
              <% end %>
              <%= if @insights.most_undervalued do %>
                <div class="bg-base-100/90 backdrop-blur rounded-xl px-3 py-2 shadow text-xs">
                  <span class="text-base-content/50">Most undervalued</span>
                  <div class="font-semibold text-base-content">
                    {@insights.most_undervalued.name}
                    <span class="text-info font-bold ml-1">
                      {Insights.format_valuation(@insights.most_undervalued.usd_adjusted)}
                    </span>
                  </div>
                </div>
              <% end %>
            </div>
          </div>

          <%!-- Rankings sidebar --%>
          <div class="w-64 border-l border-base-300 bg-base-100 overflow-y-auto hidden lg:flex flex-col">
            <div class="px-3 py-2 border-b border-base-300 text-xs font-semibold text-base-content/60 uppercase tracking-wider sticky top-0 bg-base-100">
              Rankings by Price
            </div>
            <div id="rankings-list" phx-update="stream" class="flex-1">
              <div
                id="rankings-empty"
                class="hidden only:flex items-center justify-center h-24 text-base-content/40 text-sm"
              >
                No data
              </div>
              <%= for {dom_id, %{rank: rank, entry: entry}} <- @streams.rankings do %>
                <button
                  id={dom_id}
                  phx-click="select_country"
                  phx-value-iso={entry.iso_a3}
                  class={[
                    "w-full flex items-center gap-2 px-3 py-2 text-left hover:bg-base-200 transition-colors text-sm",
                    if(@selected_country && @selected_country.iso_a3 == entry.iso_a3,
                      do: "bg-primary/10 border-r-2 border-primary",
                      else: ""
                    )
                  ]}
                >
                  <span class="text-base-content/40 text-xs w-6 text-right flex-shrink-0">
                    {rank}
                  </span>
                  <span class="flex-1 truncate font-medium">{entry.name}</span>
                  <span class="text-xs text-primary font-semibold flex-shrink-0">
                    ${Float.round(entry.dollar_price, 2)}
                  </span>
                </button>
              <% end %>
            </div>
          </div>
        </div>
      </div>

      <%!-- Country detail drawer --%>
      <%= if @show_drawer && @selected_country do %>
        <div
          class="fixed inset-y-0 right-0 w-full sm:w-96 bg-base-100 shadow-2xl border-l border-base-300 z-40 flex flex-col"
          id="country-drawer"
        >
          <%!-- Drawer header --%>
          <div class="flex items-center justify-between px-5 py-4 border-b border-base-300">
            <div>
              <h2 class="text-lg font-bold">{@selected_country.name}</h2>
              <p class="text-sm text-base-content/60">
                {@selected_country.currency_code} · {@selected_country.iso_a3}
              </p>
            </div>
            <button
              id="close-drawer-btn"
              phx-click="close_drawer"
              class="btn btn-ghost btn-sm btn-circle"
            >
              <.icon name="hero-x-mark" class="w-5 h-5" />
            </button>
          </div>

          <%!-- Current stats --%>
          <div class="grid grid-cols-2 gap-3 p-4 border-b border-base-300">
            <div class="bg-base-200 rounded-xl p-3">
              <div class="text-xs text-base-content/50 mb-1">Price (USD)</div>
              <div class="text-xl font-bold text-primary">
                ${Float.round(@selected_country.dollar_price, 2)}
              </div>
            </div>
            <div class="bg-base-200 rounded-xl p-3">
              <div class="text-xs text-base-content/50 mb-1">Local Price</div>
              <div class="text-xl font-bold">
                {Float.round(@selected_country.local_price, 2)}
                <span class="text-sm font-normal text-base-content/60">
                  {@selected_country.currency_code}
                </span>
              </div>
            </div>
            <div class="bg-base-200 rounded-xl p-3">
              <div class="text-xs text-base-content/50 mb-1">Raw vs USD</div>
              <div class={[
                "text-xl font-bold",
                valuation_color(@selected_country.usd_raw)
              ]}>
                {Insights.format_valuation(@selected_country.usd_raw)}
              </div>
            </div>
            <div class="bg-base-200 rounded-xl p-3">
              <div class="text-xs text-base-content/50 mb-1">Adj. vs USD</div>
              <div class={[
                "text-xl font-bold",
                valuation_color(@selected_country.usd_adjusted)
              ]}>
                {Insights.format_valuation(@selected_country.usd_adjusted)}
              </div>
            </div>
          </div>

          <%!-- Historical chart --%>
          <div class="flex-1 flex flex-col p-4">
            <div class="text-sm font-semibold text-base-content/60 mb-3">Price History (USD)</div>
            <%= cond do %>
              <% @country_history.loading -> %>
                <div class="flex-1 flex items-center justify-center">
                  <div class="flex flex-col items-center gap-2 text-base-content/40">
                    <div class="loading loading-spinner loading-md"></div>
                    <span class="text-xs">Loading history...</span>
                  </div>
                </div>
              <% @country_history.failed != nil -> %>
                <div class="flex-1 flex items-center justify-center text-error text-sm">
                  Failed to load history
                </div>
              <% true -> %>
                <div
                  id="country-chart"
                  phx-hook="EChartsHook"
                  phx-update="ignore"
                  class="flex-1 min-h-48"
                />
            <% end %>
          </div>

          <%!-- Compare link --%>
          <div class="p-4 border-t border-base-300">
            <a
              href={~p"/compare/#{@selected_country.iso_a3}"}
              class="btn btn-outline btn-sm w-full"
            >
              Compare with another country
            </a>
          </div>
        </div>

        <%!-- Drawer backdrop --%>
        <div
          id="drawer-backdrop"
          phx-click="close_drawer"
          class="fixed inset-0 bg-black/20 z-30 sm:hidden"
        />
      <% end %>
    </Layouts.app>
    """
  end

  # ---- Private helpers ----

  defp push_globe_update(socket, entries, metric) do
    points =
      Enum.flat_map(entries, fn entry ->
        value = Entry.metric_value(entry, String.to_existing_atom(metric))

        if value != nil do
          [
            %{
              iso: entry.iso_a3,
              name: entry.name,
              value: Float.round(value, 4),
              dollar_price: Float.round(entry.dollar_price, 2),
              currency: entry.currency_code,
              local_price: Float.round(entry.local_price, 2),
              usd_raw: entry.usd_raw && Float.round(entry.usd_raw, 4),
              usd_adjusted: entry.usd_adjusted && Float.round(entry.usd_adjusted, 4)
            }
          ]
        else
          []
        end
      end)

    push_event(socket, "update_globe", %{points: points, metric: metric})
  end

  defp push_chart_update(socket, history, metric) do
    series_data =
      Enum.map(history, fn entry ->
        value = Entry.metric_value(entry, String.to_existing_atom(metric))

        %{
          date: Date.to_iso8601(entry.date),
          value: value && Float.round(value, 4),
          dollar_price: Float.round(entry.dollar_price, 2)
        }
      end)

    push_event(socket, "update_chart", %{
      series: series_data,
      metric: metric
    })
  end

  defp resolve_date(nil, dates), do: List.last(dates)

  defp resolve_date(date_str, dates) do
    case Date.from_iso8601(date_str) do
      {:ok, date} ->
        if date in dates, do: date, else: List.last(dates)

      _ ->
        List.last(dates)
    end
  end

  defp date_index(nil, _dates), do: 0

  defp date_index(date, dates) do
    Enum.find_index(dates, fn d -> d == date end) || 0
  end

  defp valuation_color(nil), do: "text-base-content/40"
  defp valuation_color(v) when v > 0.1, do: "text-error"
  defp valuation_color(v) when v < -0.1, do: "text-info"
  defp valuation_color(_), do: "text-success"
end
