defmodule BigMacAtlasWeb.CompareLive do
  use BigMacAtlasWeb, :live_view

  alias BigMacAtlas.{DataStore, Insights}

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Big Mac Atlas — Compare")
     |> assign(:countries, DataStore.countries())}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    iso_a = Map.get(params, "iso_a")
    iso_b = Map.get(params, "iso_b")

    history_a = if iso_a, do: DataStore.history_for(iso_a), else: []
    history_b = if iso_b, do: DataStore.history_for(iso_b), else: []

    country_a = List.first(history_a)
    country_b = List.first(history_b)

    latest_a = List.last(history_a)
    latest_b = List.last(history_b)

    socket =
      socket
      |> assign(:iso_a, iso_a)
      |> assign(:iso_b, iso_b)
      |> assign(:country_a, country_a)
      |> assign(:country_b, country_b)
      |> assign(:latest_a, latest_a)
      |> assign(:latest_b, latest_b)
      |> assign(:history_a, history_a)
      |> assign(:history_b, history_b)
      |> push_compare_chart(history_a, history_b, iso_a, iso_b)

    {:noreply, socket}
  end

  @impl true
  def handle_event("select_country_a", %{"iso" => ""}, socket) do
    path =
      if socket.assigns.iso_b,
        do: ~p"/compare/#{socket.assigns.iso_b}",
        else: ~p"/compare"

    {:noreply, push_patch(socket, to: path)}
  end

  def handle_event("select_country_a", %{"iso" => iso}, socket) do
    path =
      if socket.assigns.iso_b,
        do: ~p"/compare/#{iso}/#{socket.assigns.iso_b}",
        else: ~p"/compare/#{iso}"

    {:noreply, push_patch(socket, to: path)}
  end

  def handle_event("select_country_b", %{"iso" => ""}, socket) do
    path =
      if socket.assigns.iso_a,
        do: ~p"/compare/#{socket.assigns.iso_a}",
        else: ~p"/compare"

    {:noreply, push_patch(socket, to: path)}
  end

  def handle_event("select_country_b", %{"iso" => iso}, socket) do
    path =
      if socket.assigns.iso_a,
        do: ~p"/compare/#{socket.assigns.iso_a}/#{iso}",
        else: ~p"/compare/#{iso}"

    {:noreply, push_patch(socket, to: path)}
  end

  def handle_event("chart_hook_ready", _, socket) do
    {:noreply,
     push_compare_chart(
       socket,
       socket.assigns.history_a,
       socket.assigns.history_b,
       socket.assigns.iso_a,
       socket.assigns.iso_b
     )}
  end

  def handle_event(_event, _params, socket), do: {:noreply, socket}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="max-w-5xl mx-auto">
        <div class="mb-6">
          <h1 class="text-2xl font-bold">Country Comparison</h1>
          <p class="text-base-content/60 text-sm mt-1">
            Compare Big Mac prices and currency valuations between two countries over time.
          </p>
        </div>

        <%!-- Country selectors --%>
        <div class="grid grid-cols-2 gap-4 mb-6">
          <div id="country-a-selector">
            <label
              for="select-country-a"
              class="text-xs font-semibold text-base-content/60 uppercase tracking-wider mb-2 block"
            >
              Country A
            </label>
            <form id="form-country-a" phx-change="select_country_a">
              <select
                class="select select-bordered w-full"
                name="iso"
                id="select-country-a"
              >
                <option value="">Select a country...</option>
                <%= for country <- @countries do %>
                  <option value={country.iso_a3} selected={country.iso_a3 == @iso_a}>
                    {country.name}
                  </option>
                <% end %>
              </select>
            </form>
          </div>

          <div id="country-b-selector">
            <label
              for="select-country-b"
              class="text-xs font-semibold text-base-content/60 uppercase tracking-wider mb-2 block"
            >
              Country B
            </label>
            <form id="form-country-b" phx-change="select_country_b">
              <select
                class="select select-bordered w-full"
                name="iso"
                id="select-country-b"
              >
                <option value="">Select a country...</option>
                <%= for country <- @countries do %>
                  <option value={country.iso_a3} selected={country.iso_a3 == @iso_b}>
                    {country.name}
                  </option>
                <% end %>
              </select>
            </form>
          </div>
        </div>

        <%!-- Stat comparison row — always rendered so layout is stable --%>
        <div class="grid grid-cols-2 gap-4 mb-6">
          <div id="stats-a" class="bg-base-200 rounded-2xl p-4 space-y-3 min-h-[10rem]">
            <%= if @latest_a do %>
              <div class="font-bold text-lg">{@latest_a.name}</div>
              <.stat_row label="Price (USD)" value={"$#{Float.round(@latest_a.dollar_price, 2)}"} />
              <.stat_row
                label="Raw vs USD"
                value={Insights.format_valuation(@latest_a.usd_raw)}
                color={valuation_color(@latest_a.usd_raw)}
              />
              <.stat_row
                label="Adj. vs USD"
                value={Insights.format_valuation(@latest_a.usd_adjusted)}
                color={valuation_color(@latest_a.usd_adjusted)}
              />
              <.stat_row label="Currency" value={@latest_a.currency_code} />
              <.stat_row
                label="Local price"
                value={"#{Float.round(@latest_a.local_price, 2)} #{@latest_a.currency_code}"}
              />
            <% else %>
              <div class="text-base-content/30 text-sm flex items-center justify-center h-full pt-8">
                Select Country A above
              </div>
            <% end %>
          </div>

          <div id="stats-b" class="bg-base-200 rounded-2xl p-4 space-y-3 min-h-[10rem]">
            <%= if @latest_b do %>
              <div class="font-bold text-lg">{@latest_b.name}</div>
              <.stat_row label="Price (USD)" value={"$#{Float.round(@latest_b.dollar_price, 2)}"} />
              <.stat_row
                label="Raw vs USD"
                value={Insights.format_valuation(@latest_b.usd_raw)}
                color={valuation_color(@latest_b.usd_raw)}
              />
              <.stat_row
                label="Adj. vs USD"
                value={Insights.format_valuation(@latest_b.usd_adjusted)}
                color={valuation_color(@latest_b.usd_adjusted)}
              />
              <.stat_row label="Currency" value={@latest_b.currency_code} />
              <.stat_row
                label="Local price"
                value={"#{Float.round(@latest_b.local_price, 2)} #{@latest_b.currency_code}"}
              />
            <% else %>
              <div class="text-base-content/30 text-sm flex items-center justify-center h-full pt-8">
                Select Country B above
              </div>
            <% end %>
          </div>
        </div>

        <%!-- Price difference callout --%>
        <%= if @latest_a && @latest_b do %>
          <div class="bg-base-200 rounded-2xl p-4 mb-6 text-center" id="price-diff">
            <% diff = Float.round(abs(@latest_a.dollar_price - @latest_b.dollar_price), 2) %>
            <% cheaper =
              if @latest_a.dollar_price < @latest_b.dollar_price, do: @latest_a, else: @latest_b %>
            <p class="text-base-content/60 text-sm">
              A Big Mac is <span class="font-bold text-primary text-base">${diff}</span>
              cheaper in <span class="font-bold">{cheaper.name}</span>
              than in
              <span class="font-bold">
                {if cheaper.iso_a3 == @latest_a.iso_a3, do: @latest_b.name, else: @latest_a.name}
              </span>
            </p>
          </div>
        <% end %>

        <%!-- Comparison chart — always in DOM so EChartsHook mounts once --%>
        <div class="bg-base-200 rounded-2xl p-4" id="compare-chart-container">
          <div class="text-sm font-semibold text-base-content/60 mb-3">
            Price History Comparison (USD)
          </div>
          <div
            id="compare-chart"
            phx-hook="EChartsHook"
            phx-update="ignore"
            class="h-72"
          />
          <%= if !@iso_a && !@iso_b do %>
            <div
              id="compare-chart-placeholder"
              class="h-72 -mt-72 flex items-center justify-center text-base-content/30 text-sm pointer-events-none"
            >
              Select at least one country to see the chart
            </div>
          <% end %>
        </div>
      </div>
    </Layouts.app>
    """
  end

  defp stat_row(assigns) do
    assigns = assign_new(assigns, :color, fn -> "text-base-content" end)

    ~H"""
    <div class="flex justify-between items-center text-sm">
      <span class="text-base-content/60">{@label}</span>
      <span class={["font-semibold", @color]}>{@value}</span>
    </div>
    """
  end

  defp push_compare_chart(socket, history_a, history_b, iso_a, iso_b) do
    name_a = history_a |> List.first() |> then(fn e -> if e, do: e.name, else: iso_a end)
    name_b = history_b |> List.first() |> then(fn e -> if e, do: e.name, else: iso_b end)

    series_a =
      Enum.map(history_a, fn e -> [Date.to_iso8601(e.date), Float.round(e.dollar_price, 2)] end)

    series_b =
      Enum.map(history_b, fn e -> [Date.to_iso8601(e.date), Float.round(e.dollar_price, 2)] end)

    push_event(socket, "update_chart", %{
      compare: true,
      series_a: %{name: name_a || "Country A", data: series_a},
      series_b: %{name: name_b || "Country B", data: series_b}
    })
  end

  defp valuation_color(nil), do: "text-base-content/40"
  defp valuation_color(v) when v > 0.1, do: "text-error"
  defp valuation_color(v) when v < -0.1, do: "text-info"
  defp valuation_color(_), do: "text-success"
end
