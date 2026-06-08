defmodule BigMacAtlas.Insights do
  @moduledoc """
  Pure functions computing interesting facts from the dataset for a given date.
  All functions take a list of `BigMacAtlas.Entry` structs and return maps
  suitable for rendering in the UI.
  """

  alias BigMacAtlas.Entry

  @doc """
  Returns the n most expensive countries by `dollar_price` for the given entries.
  """
  @spec most_expensive([Entry.t()], non_neg_integer()) :: [Entry.t()]
  def most_expensive(entries, n \\ 5) do
    entries
    |> Enum.filter(fn e -> e.dollar_price != nil end)
    |> Enum.sort_by(fn e -> e.dollar_price end, :desc)
    |> Enum.take(n)
  end

  @doc """
  Returns the n cheapest countries by `dollar_price`.
  """
  @spec cheapest([Entry.t()], non_neg_integer()) :: [Entry.t()]
  def cheapest(entries, n \\ 5) do
    entries
    |> Enum.filter(fn e -> e.dollar_price != nil end)
    |> Enum.sort_by(fn e -> e.dollar_price end, :asc)
    |> Enum.take(n)
  end

  @doc """
  Returns the most overvalued currency by `usd_adjusted`.
  """
  @spec most_overvalued([Entry.t()]) :: Entry.t() | nil
  def most_overvalued(entries) do
    entries
    |> Enum.filter(fn e -> e.usd_adjusted != nil end)
    |> Enum.max_by(fn e -> e.usd_adjusted end, fn -> nil end)
  end

  @doc """
  Returns the most undervalued currency by `usd_adjusted`.
  """
  @spec most_undervalued([Entry.t()]) :: Entry.t() | nil
  def most_undervalued(entries) do
    entries
    |> Enum.filter(fn e -> e.usd_adjusted != nil end)
    |> Enum.min_by(fn e -> e.usd_adjusted end, fn -> nil end)
  end

  @doc """
  Computes country rankings by `dollar_price` for the given entries.
  Returns a list of `%{rank, entry}` maps sorted by rank (most expensive first).
  """
  @spec rankings_by_price([Entry.t()]) :: [%{rank: non_neg_integer(), entry: Entry.t()}]
  def rankings_by_price(entries) do
    entries
    |> Enum.filter(fn e -> e.dollar_price != nil end)
    |> Enum.sort_by(fn e -> e.dollar_price end, :desc)
    |> Enum.with_index(1)
    |> Enum.map(fn {entry, rank} -> %{rank: rank, entry: entry} end)
  end

  @doc """
  Computes country rankings by `usd_adjusted` for the given entries.
  """
  @spec rankings_by_adjusted([Entry.t()]) :: [%{rank: non_neg_integer(), entry: Entry.t()}]
  def rankings_by_adjusted(entries) do
    entries
    |> Enum.filter(fn e -> e.usd_adjusted != nil end)
    |> Enum.sort_by(fn e -> e.usd_adjusted end, :desc)
    |> Enum.with_index(1)
    |> Enum.map(fn {entry, rank} -> %{rank: rank, entry: entry} end)
  end

  @doc """
  Finds the country with the biggest price increase between consecutive date entries.
  Requires a list of all entries across all dates. Returns `nil` if fewer than 2 dates.
  """
  @spec biggest_yearly_increase([Entry.t()]) :: %{entry: Entry.t(), increase_pct: float()} | nil
  def biggest_yearly_increase(all_entries) do
    all_entries
    |> Enum.group_by(fn e -> e.iso_a3 end)
    |> Enum.flat_map(fn {_iso, entries} ->
      sorted = Enum.sort_by(entries, fn e -> e.date end, Date)

      sorted
      |> Enum.zip(Enum.drop(sorted, 1))
      |> Enum.flat_map(fn {older, newer} ->
        if older.dollar_price && older.dollar_price > 0 && newer.dollar_price do
          pct = (newer.dollar_price - older.dollar_price) / older.dollar_price * 100
          [%{entry: newer, increase_pct: pct}]
        else
          []
        end
      end)
    end)
    |> Enum.max_by(fn item -> item.increase_pct end, fn -> nil end)
  end

  @doc """
  Returns a compact summary of key insights for a given date's entries.
  """
  @spec summary([Entry.t()]) :: map()
  def summary(entries) do
    %{
      most_expensive: List.first(most_expensive(entries, 1)),
      cheapest: List.first(cheapest(entries, 1)),
      most_overvalued: most_overvalued(entries),
      most_undervalued: most_undervalued(entries),
      entry_count: length(entries)
    }
  end

  @doc """
  Formats a valuation index as a percentage string, e.g. `+12.3%` or `-8.5%`.
  The raw value is a ratio (e.g. 0.123 means 12.3% overvalued).
  """
  @spec format_valuation(float() | nil) :: String.t()
  def format_valuation(nil), do: "N/A"

  def format_valuation(val) do
    pct = Float.round(val * 100, 1)
    sign = if pct >= 0, do: "+", else: ""
    "#{sign}#{pct}%"
  end
end
