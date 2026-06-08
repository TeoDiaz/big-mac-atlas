defmodule BigMacAtlasWeb.StoryLive do
  @moduledoc """
  Guided storytelling mode explaining the Big Mac Index concept.
  Uses PubSub to broadcast progress so multiple tabs stay in sync,
  and `Process.send_after/3` for auto-advance timing.
  """

  use BigMacAtlasWeb, :live_view

  alias BigMacAtlas.{DataStore, Insights}

  @story_steps [
    %{
      id: :intro,
      title: "What is the Big Mac Index?",
      body: """
      In 1986, The Economist invented the Big Mac Index as a lighthearted guide to whether currencies
      are at their "correct" level. It is based on the theory of purchasing-power parity (PPP) —
      the notion that in the long run, exchange rates should move towards the rate that would
      equalise the prices of an identical basket of goods and services in any two countries.
      """,
      metric: "dollar_price",
      highlight_iso: nil,
      date_offset: :latest
    },
    %{
      id: :ppp,
      title: "Purchasing Power Parity",
      body: """
      A Big Mac costs roughly the same amount of labor to produce everywhere. If a Big Mac costs
      $5 in the United States and £4 in Britain, the implied PPP exchange rate is $1.25 per pound.
      If the actual rate is $1.30, sterling is 4% overvalued against the dollar.
      """,
      metric: "usd_raw",
      highlight_iso: "GBR",
      date_offset: :latest
    },
    %{
      id: :adjustment,
      title: "The GDP Adjustment",
      body: """
      Raw PPP comparisons are unfair to poorer countries: labour is cheaper there, so
      prices are structurally lower. The adjusted index regresses Big Mac prices on GDP per capita,
      then shows whether a country is above or below the expected price line.
      This removes the Balassa-Samuelson effect.
      """,
      metric: "usd_adjusted",
      highlight_iso: nil,
      date_offset: :latest
    },
    %{
      id: :overvalued,
      title: "Most Overvalued Currencies",
      body: """
      These countries consistently show Big Mac prices well above their GDP-adjusted expectation.
      This suggests their currencies may be overvalued, or that local factors (wages, rents, taxes)
      push Big Mac prices higher than the global model predicts.
      """,
      metric: "usd_adjusted",
      highlight_iso: :most_overvalued,
      date_offset: :latest
    },
    %{
      id: :undervalued,
      title: "Most Undervalued Currencies",
      body: """
      Countries in this category have Big Mac prices well below their GDP-adjusted expectation.
      Emerging markets often appear here — this suggests their currencies may have room to appreciate,
      or that local labour and input costs keep prices structurally low.
      """,
      metric: "usd_adjusted",
      highlight_iso: :most_undervalued,
      date_offset: :latest
    },
    %{
      id: :history,
      title: "24 Years of Burger Economics",
      body: """
      The Big Mac Index has been published since 1986. Over the past two decades, we can see how
      the 2008 financial crisis, quantitative easing programmes, and the 2022 inflation surge all
      left their mark on relative currency valuations. Use the explorer to travel through time.
      """,
      metric: "dollar_price",
      highlight_iso: "USA",
      date_offset: :earliest
    },
    %{
      id: :explore,
      title: "Now Explore the Data",
      body: """
      You've seen the basics. Now use the interactive explorer to dig deeper: compare countries,
      watch currencies appreciate or depreciate over decades, and see how global events changed
      the price of a burger around the world.
      """,
      metric: "usd_adjusted",
      highlight_iso: nil,
      date_offset: :latest
    }
  ]

  @pubsub_topic "story:global"

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(BigMacAtlas.PubSub, @pubsub_topic)
    end

    {:ok,
     socket
     |> assign(:page_title, "Big Mac Atlas — The Story")
     |> assign(:steps, @story_steps)
     |> assign(:step_index, 0)
     |> assign(:auto_advance, false)
     |> assign(:advance_ref, nil)
     |> apply_step(0)}
  end

  @impl true
  def handle_event("goto_step", %{"index" => index_str}, socket) do
    index = String.to_integer(index_str)

    Phoenix.PubSub.broadcast(BigMacAtlas.PubSub, @pubsub_topic, {:story_step, index})

    {:noreply,
     socket
     |> stop_auto_advance()
     |> apply_step(index)}
  end

  def handle_event("next_step", _, socket) do
    next = min(socket.assigns.step_index + 1, length(@story_steps) - 1)

    Phoenix.PubSub.broadcast(BigMacAtlas.PubSub, @pubsub_topic, {:story_step, next})

    {:noreply,
     socket
     |> stop_auto_advance()
     |> apply_step(next)}
  end

  def handle_event("prev_step", _, socket) do
    prev = max(socket.assigns.step_index - 1, 0)

    {:noreply,
     socket
     |> stop_auto_advance()
     |> apply_step(prev)}
  end

  def handle_event("toggle_auto", _, socket) do
    if socket.assigns.auto_advance do
      {:noreply, stop_auto_advance(socket)}
    else
      ref = Process.send_after(self(), :auto_advance, 6_000)
      {:noreply, assign(socket, auto_advance: true, advance_ref: ref)}
    end
  end

  def handle_event("globe_hook_ready", _, socket) do
    {:noreply, apply_step(socket, socket.assigns.step_index)}
  end

  @impl true
  def handle_info(:auto_advance, socket) do
    if socket.assigns.auto_advance do
      next = socket.assigns.step_index + 1

      if next >= length(@story_steps) do
        {:noreply, assign(socket, auto_advance: false, advance_ref: nil)}
      else
        ref = Process.send_after(self(), :auto_advance, 6_000)

        Phoenix.PubSub.broadcast(BigMacAtlas.PubSub, @pubsub_topic, {:story_step, next})

        {:noreply,
         socket
         |> assign(:advance_ref, ref)
         |> apply_step(next)}
      end
    else
      {:noreply, socket}
    end
  end

  def handle_info({:story_step, index}, socket) do
    {:noreply, apply_step(socket, index)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} full_bleed={true}>
      <div class="flex h-[calc(100vh-4rem)]">
        <%!-- Story panel --%>
        <div class="w-96 flex-shrink-0 bg-base-100 border-r border-base-300 flex flex-col">
          <%!-- Progress dots --%>
          <div class="flex items-center gap-2 p-4 border-b border-base-300">
            <%= for {step, idx} <- Enum.with_index(@steps) do %>
              <button
                id={"step-dot-#{idx}"}
                phx-click="goto_step"
                phx-value-index={idx}
                class={[
                  "rounded-full transition-all duration-300",
                  if(idx == @step_index,
                    do: "w-6 h-2.5 bg-primary",
                    else: "w-2.5 h-2.5 bg-base-300 hover:bg-base-content/40"
                  )
                ]}
                title={step.title}
              />
            <% end %>
            <div class="ml-auto flex items-center gap-2">
              <span class="text-xs text-base-content/40">
                {@step_index + 1}/{length(@steps)}
              </span>
              <button
                id="auto-advance-btn"
                phx-click="toggle_auto"
                class={[
                  "btn btn-xs gap-1",
                  if(@auto_advance, do: "btn-warning", else: "btn-ghost")
                ]}
              >
                <%= if @auto_advance do %>
                  <.icon name="hero-pause-solid" class="w-3 h-3" /> Auto
                <% else %>
                  <.icon name="hero-play-solid" class="w-3 h-3" /> Auto
                <% end %>
              </button>
            </div>
          </div>

          <%!-- Step content --%>
          <div class="flex-1 p-6 overflow-y-auto" id={"step-content-#{@step_index}"}>
            <h2 class="text-xl font-bold mb-4 text-base-content">
              {@current_step.title}
            </h2>
            <p class="text-base-content/70 leading-relaxed text-sm">
              {@current_step.body}
            </p>

            <%!-- Highlighted country callout --%>
            <%= if @highlighted_entry do %>
              <div class="mt-6 bg-primary/10 border border-primary/20 rounded-xl p-4">
                <div class="font-semibold text-base-content">{@highlighted_entry.name}</div>
                <div class="flex gap-4 mt-2 text-sm">
                  <div>
                    <span class="text-base-content/50">Price: </span>
                    <span class="font-semibold text-primary">
                      ${Float.round(@highlighted_entry.dollar_price, 2)}
                    </span>
                  </div>
                  <%= if @highlighted_entry.usd_adjusted do %>
                    <div>
                      <span class="text-base-content/50">Adj: </span>
                      <span class={["font-semibold", valuation_color(@highlighted_entry.usd_adjusted)]}>
                        {Insights.format_valuation(@highlighted_entry.usd_adjusted)}
                      </span>
                    </div>
                  <% end %>
                </div>
              </div>
            <% end %>
          </div>

          <%!-- Navigation --%>
          <div class="p-4 border-t border-base-300 flex gap-2">
            <button
              id="prev-step-btn"
              phx-click="prev_step"
              disabled={@step_index == 0}
              class="btn btn-outline btn-sm flex-1 disabled:opacity-30"
            >
              <.icon name="hero-arrow-left" class="w-4 h-4" /> Back
            </button>

            <%= if @step_index < length(@steps) - 1 do %>
              <button
                id="next-step-btn"
                phx-click="next_step"
                class="btn btn-primary btn-sm flex-1"
              >
                Next <.icon name="hero-arrow-right" class="w-4 h-4" />
              </button>
            <% else %>
              <a href="/" class="btn btn-primary btn-sm flex-1">
                Explore <.icon name="hero-globe-alt" class="w-4 h-4" />
              </a>
            <% end %>
          </div>
        </div>

        <%!-- Globe --%>
        <div class="flex-1 relative">
          <div
            id="story-globe"
            phx-hook="GlobeHook"
            phx-update="ignore"
            class="w-full h-full"
          />
          <%!-- Metric label overlay --%>
          <div class="absolute top-4 right-4 bg-base-100/90 backdrop-blur rounded-xl px-3 py-2 text-xs font-medium text-base-content/60">
            <%= case @current_step.metric do %>
              <% "dollar_price" -> %>
                Showing: Price (USD)
              <% "usd_raw" -> %>
                Showing: Raw Index
              <% _ -> %>
                Showing: Adjusted Index
            <% end %>
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end

  # ---- Private helpers ----

  defp apply_step(socket, index) do
    step = Enum.at(@story_steps, index)
    dates = DataStore.dates()

    date =
      case step.date_offset do
        :latest -> List.last(dates)
        :earliest -> List.first(dates)
        _ -> List.last(dates)
      end

    entries = if date, do: DataStore.entries_for_date(Date.to_iso8601(date)), else: []

    highlighted_entry =
      case step.highlight_iso do
        nil -> nil
        :most_overvalued -> Insights.most_overvalued(entries)
        :most_undervalued -> Insights.most_undervalued(entries)
        iso -> Enum.find(entries, fn e -> e.iso_a3 == iso end)
      end

    push_event(
      socket
      |> assign(:step_index, index)
      |> assign(:current_step, step)
      |> assign(:highlighted_entry, highlighted_entry),
      "update_globe",
      %{
        points: build_points(entries, step.metric),
        metric: step.metric
      }
    )
  end

  defp build_points(entries, metric) do
    Enum.flat_map(entries, fn entry ->
      value = BigMacAtlas.Entry.metric_value(entry, String.to_existing_atom(metric))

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
  end

  defp stop_auto_advance(socket) do
    if socket.assigns.advance_ref do
      Process.cancel_timer(socket.assigns.advance_ref)
    end

    assign(socket, auto_advance: false, advance_ref: nil)
  end

  defp valuation_color(nil), do: "text-base-content/40"
  defp valuation_color(v) when v > 0.1, do: "text-error"
  defp valuation_color(v) when v < -0.1, do: "text-info"
  defp valuation_color(_), do: "text-success"
end
