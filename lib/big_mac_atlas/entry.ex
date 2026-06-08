defmodule BigMacAtlas.Entry do
  @moduledoc """
  Represents a single Big Mac Index observation for one country at one point in time.

  Field semantics:
  - `usd_raw` — raw PPP index vs USD; negative = undervalued, positive = overvalued
  - `usd_adjusted` — GDP-adjusted index; controls for Balassa-Samuelson effect
  - `dollar_price` — local_price / dollar_ex; comparable cross-country
  - `adj_price` — GDP-regression residual price in USD
  """

  NimbleCSV.define(BigMacAtlas.CSVParser, separator: ",", escape: "\"")

  @enforce_keys [:date, :iso_a3, :name, :currency_code, :local_price, :dollar_ex, :dollar_price]
  defstruct [
    :date,
    :iso_a3,
    :name,
    :currency_code,
    :local_price,
    :dollar_ex,
    :dollar_price,
    :usd_raw,
    :eur_raw,
    :gbp_raw,
    :jpy_raw,
    :cny_raw,
    :gdp_dollar,
    :adj_price,
    :usd_adjusted,
    :eur_adjusted,
    :gbp_adjusted,
    :jpy_adjusted,
    :cny_adjusted
  ]

  @type t :: %__MODULE__{
          date: Date.t(),
          iso_a3: String.t(),
          name: String.t(),
          currency_code: String.t(),
          local_price: float(),
          dollar_ex: float(),
          dollar_price: float(),
          usd_raw: float() | nil,
          eur_raw: float() | nil,
          gbp_raw: float() | nil,
          jpy_raw: float() | nil,
          cny_raw: float() | nil,
          gdp_dollar: float() | nil,
          adj_price: float() | nil,
          usd_adjusted: float() | nil,
          eur_adjusted: float() | nil,
          gbp_adjusted: float() | nil,
          jpy_adjusted: float() | nil,
          cny_adjusted: float() | nil
        }

  @doc """
  Parses a CSV binary (with header row) into a list of Entry structs.
  Rows with missing required fields are silently dropped.
  """
  @spec parse_csv(binary()) :: [t()]
  def parse_csv(csv_binary) do
    csv_binary
    |> BigMacAtlas.CSVParser.parse_string()
    |> Enum.reduce([], fn row, acc ->
      case from_row(row) do
        {:ok, entry} -> [entry | acc]
        :error -> acc
      end
    end)
    |> Enum.reverse()
  end

  # Column order from the full-index CSV (0-indexed):
  # 0:date 1:iso_a3 2:currency_code 3:name 4:local_price 5:dollar_ex 6:dollar_price
  # 7:USD_raw 8:EUR_raw 9:GBP_raw 10:JPY_raw 11:CNY_raw 12:GDP_bigmac
  # 13:adj_price 14:USD_adjusted 15:EUR_adjusted 16:GBP_adjusted 17:JPY_adjusted 18:CNY_adjusted
  defp from_row([
         date_str,
         iso_a3,
         currency_code,
         name,
         local_price_str,
         dollar_ex_str,
         dollar_price_str,
         usd_raw_str,
         eur_raw_str,
         gbp_raw_str,
         jpy_raw_str,
         cny_raw_str,
         gdp_bigmac_str,
         adj_price_str,
         usd_adjusted_str,
         eur_adjusted_str,
         gbp_adjusted_str,
         jpy_adjusted_str,
         cny_adjusted_str
       ]) do
    with {:ok, date} <- parse_date(date_str),
         {:ok, local_price} <- parse_float(local_price_str),
         {:ok, dollar_ex} <- parse_float(dollar_ex_str),
         {:ok, dollar_price} <- parse_float(dollar_price_str) do
      {:ok,
       %__MODULE__{
         date: date,
         iso_a3: String.trim(iso_a3),
         name: String.trim(name),
         currency_code: String.trim(currency_code),
         local_price: local_price,
         dollar_ex: dollar_ex,
         dollar_price: dollar_price,
         usd_raw: parse_float_opt(usd_raw_str),
         eur_raw: parse_float_opt(eur_raw_str),
         gbp_raw: parse_float_opt(gbp_raw_str),
         jpy_raw: parse_float_opt(jpy_raw_str),
         cny_raw: parse_float_opt(cny_raw_str),
         gdp_dollar: parse_float_opt(gdp_bigmac_str),
         adj_price: parse_float_opt(adj_price_str),
         usd_adjusted: parse_float_opt(usd_adjusted_str),
         eur_adjusted: parse_float_opt(eur_adjusted_str),
         gbp_adjusted: parse_float_opt(gbp_adjusted_str),
         jpy_adjusted: parse_float_opt(jpy_adjusted_str),
         cny_adjusted: parse_float_opt(cny_adjusted_str)
       }}
    else
      _ -> :error
    end
  end

  defp from_row(_), do: :error

  defp parse_date(str) do
    case Date.from_iso8601(String.trim(str)) do
      {:ok, date} -> {:ok, date}
      _ -> :error
    end
  end

  defp parse_float(str) do
    case Float.parse(String.trim(str)) do
      {f, _} -> {:ok, f}
      :error -> :error
    end
  end

  defp parse_float_opt(str) do
    trimmed = String.trim(str)

    if trimmed == "" do
      nil
    else
      case Float.parse(trimmed) do
        {f, _} -> f
        :error -> nil
      end
    end
  end

  @doc """
  Returns the metric value for a given metric key atom.
  """
  @spec metric_value(t(), atom()) :: float() | nil
  def metric_value(%__MODULE__{} = entry, metric) do
    case metric do
      :dollar_price -> entry.dollar_price
      :usd_raw -> entry.usd_raw
      :usd_adjusted -> entry.usd_adjusted
      _ -> nil
    end
  end
end
