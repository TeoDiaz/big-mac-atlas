defmodule BigMacAtlas.DataStore do
  @moduledoc """
  Read-only API over data stored in `:persistent_term`.

  All functions are O(1) key lookups — no message-passing to a GenServer.
  The data is populated at startup by `BigMacAtlas.DataLoader`.
  """

  @key_all :big_mac_all_entries
  @key_by_iso :big_mac_by_iso
  @key_by_date :big_mac_by_date
  @key_dates :big_mac_dates
  @key_countries :big_mac_countries
  @key_loaded_at :big_mac_loaded_at

  @doc "Store all processed data into persistent_term."
  @spec store(map()) :: :ok
  def store(%{entries: entries}) do
    by_iso =
      Enum.group_by(entries, & &1.iso_a3)
      |> Map.new(fn {iso, list} ->
        {iso, Enum.sort_by(list, & &1.date, Date)}
      end)

    by_date =
      Enum.group_by(entries, fn e -> Date.to_iso8601(e.date) end)

    dates =
      entries
      |> Enum.map(& &1.date)
      |> Enum.uniq()
      |> Enum.sort(Date)

    countries =
      entries
      |> Enum.map(fn e -> %{iso_a3: e.iso_a3, name: e.name} end)
      |> Enum.uniq_by(& &1.iso_a3)
      |> Enum.sort_by(& &1.name)

    :persistent_term.put(@key_all, entries)
    :persistent_term.put(@key_by_iso, by_iso)
    :persistent_term.put(@key_by_date, by_date)
    :persistent_term.put(@key_dates, dates)
    :persistent_term.put(@key_countries, countries)
    :persistent_term.put(@key_loaded_at, DateTime.utc_now())

    :ok
  end

  @doc "All entries, in CSV order."
  @spec all_entries() :: [BigMacAtlas.Entry.t()]
  def all_entries, do: :persistent_term.get(@key_all, [])

  @doc "History for a single country, sorted oldest→newest."
  @spec history_for(String.t()) :: [BigMacAtlas.Entry.t()]
  def history_for(iso_a3) do
    :persistent_term.get(@key_by_iso, %{})
    |> Map.get(iso_a3, [])
  end

  @doc "All entries for a specific date string (ISO 8601)."
  @spec entries_for_date(String.t()) :: [BigMacAtlas.Entry.t()]
  def entries_for_date(date_str) do
    :persistent_term.get(@key_by_date, %{})
    |> Map.get(date_str, [])
  end

  @doc "Sorted list of all available Date values."
  @spec dates() :: [Date.t()]
  def dates, do: :persistent_term.get(@key_dates, [])

  @doc "Returns the most recent available date."
  @spec latest_date() :: Date.t() | nil
  def latest_date, do: List.last(dates())

  @doc "Sorted list of all countries with their ISO alpha-3 codes."
  @spec countries() :: [%{iso_a3: String.t(), name: String.t()}]
  def countries, do: :persistent_term.get(@key_countries, [])

  @doc "When was data last loaded."
  @spec loaded_at() :: DateTime.t() | nil
  def loaded_at, do: :persistent_term.get(@key_loaded_at, nil)

  @doc "True if data has been loaded."
  @spec loaded?() :: boolean()
  def loaded? do
    case :persistent_term.get(@key_loaded_at, nil) do
      nil -> false
      _ -> true
    end
  end
end
