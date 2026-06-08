defmodule BigMacAtlas.EntryPropertyTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias BigMacAtlas.Entry

  @header "date,iso_a3,currency_code,name,local_price,dollar_ex,dollar_price,USD_raw,EUR_raw,GBP_raw,JPY_raw,CNY_raw,GDP_bigmac,adj_price,USD_adjusted,EUR_adjusted,GBP_adjusted,JPY_adjusted,CNY_adjusted"

  defp iso_gen do
    gen all(chars <- list_of(StreamData.integer(?A..?Z), length: 3)) do
      List.to_string(chars)
    end
  end

  defp positive_float_gen do
    StreamData.float(min: 0.01, max: 1000.0)
  end

  defp csv_row_gen do
    gen all(
          year <- integer(2000..2024),
          month <- member_of([1, 7]),
          iso <- iso_gen(),
          currency <- iso_gen(),
          name <- string(:alphanumeric, min_length: 2, max_length: 20),
          local_price <- positive_float_gen(),
          dollar_ex <- positive_float_gen(),
          dollar_price <- positive_float_gen()
        ) do
      date = "#{year}-#{String.pad_leading("#{month}", 2, "0")}-01"

      "#{date},#{iso},#{currency},#{name},#{local_price},#{dollar_ex},#{dollar_price},,,,,,,,,,,,\n"
    end
  end

  property "any validly-structured row with numeric prices parses to an Entry" do
    check all(row <- csv_row_gen()) do
      csv = @header <> "\n" <> row
      entries = Entry.parse_csv(csv)

      assert length(entries) == 1
      [entry] = entries
      assert is_struct(entry, Entry)
      assert is_float(entry.dollar_price)
      assert entry.dollar_price > 0
    end
  end

  property "parsed ISO codes are 3 characters" do
    check all(row <- csv_row_gen()) do
      csv = @header <> "\n" <> row
      entries = Entry.parse_csv(csv)

      for entry <- entries do
        assert String.length(entry.iso_a3) == 3
      end
    end
  end

  property "metric_value returns nil for unknown metrics" do
    check all(row <- csv_row_gen()) do
      csv = @header <> "\n" <> row
      entries = Entry.parse_csv(csv)

      for entry <- entries do
        assert Entry.metric_value(entry, :nonexistent_metric) == nil
      end
    end
  end

  property "rankings are a permutation of the input entries" do
    alias BigMacAtlas.Insights

    check all(rows <- list_of(csv_row_gen(), min_length: 2, max_length: 20)) do
      csv = @header <> "\n" <> Enum.join(rows)
      entries = Entry.parse_csv(csv)

      if length(entries) > 0 do
        ranked = Insights.rankings_by_price(entries)
        ranked_isos = Enum.map(ranked, fn %{entry: e} -> e.iso_a3 end)

        original_isos =
          entries |> Enum.filter(fn e -> e.dollar_price != nil end) |> Enum.map(& &1.iso_a3)

        assert Enum.sort(ranked_isos) == Enum.sort(original_isos)
      end
    end
  end

  property "rankings ranks are always sequential starting at 1" do
    alias BigMacAtlas.Insights

    check all(rows <- list_of(csv_row_gen(), min_length: 1, max_length: 15)) do
      csv = @header <> "\n" <> Enum.join(rows)
      entries = Entry.parse_csv(csv)
      ranked = Insights.rankings_by_price(entries)
      ranks = Enum.map(ranked, & &1.rank)

      assert ranks == Enum.to_list(1..length(ranked))
    end
  end
end
