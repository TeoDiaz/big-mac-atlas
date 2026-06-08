defmodule BigMacAtlas.InsightsTest do
  use ExUnit.Case, async: true

  alias BigMacAtlas.{Entry, Insights}

  @fixture_path Path.join([__DIR__, "..", "fixtures", "big-mac-fixture.csv"])

  defp load_entries do
    @fixture_path
    |> File.read!()
    |> Entry.parse_csv()
    |> Enum.filter(fn e -> e.date.year == 2000 end)
  end

  describe "most_expensive/2" do
    test "returns entries sorted by dollar_price descending" do
      entries = load_entries()
      result = Insights.most_expensive(entries, 2)

      prices = Enum.map(result, & &1.dollar_price)
      assert prices == Enum.sort(prices, :desc)
    end

    test "returns at most n results" do
      entries = load_entries()
      assert length(Insights.most_expensive(entries, 1)) == 1
      assert length(Insights.most_expensive(entries, 2)) == 2
    end

    test "Switzerland is most expensive in 2000 fixture" do
      entries = load_entries()
      [top | _] = Insights.most_expensive(entries, 1)
      assert top.iso_a3 == "CHE"
    end
  end

  describe "cheapest/2" do
    test "returns entries sorted by dollar_price ascending" do
      entries = load_entries()
      result = Insights.cheapest(entries, 2)

      prices = Enum.map(result, & &1.dollar_price)
      assert prices == Enum.sort(prices, :asc)
    end

    test "Australia is cheapest in 2000 fixture" do
      entries = load_entries()
      [bottom | _] = Insights.cheapest(entries, 1)
      assert bottom.iso_a3 == "AUS"
    end
  end

  describe "most_overvalued/1" do
    test "returns entry with highest usd_adjusted" do
      entries = load_entries()
      result = Insights.most_overvalued(entries)

      assert result != nil

      max_val =
        entries
        |> Enum.filter(fn e -> e.usd_adjusted != nil end)
        |> Enum.max_by(fn e -> e.usd_adjusted end)

      assert result.iso_a3 == max_val.iso_a3
    end

    test "returns nil when no entries have usd_adjusted" do
      entries = [
        %Entry{
          date: ~D[2024-01-01],
          iso_a3: "TST",
          name: "Test",
          currency_code: "TST",
          local_price: 1.0,
          dollar_ex: 1.0,
          dollar_price: 1.0,
          usd_adjusted: nil
        }
      ]

      assert Insights.most_overvalued(entries) == nil
    end
  end

  describe "most_undervalued/1" do
    test "returns entry with lowest usd_adjusted" do
      entries = load_entries()
      result = Insights.most_undervalued(entries)

      assert result != nil

      min_val =
        entries
        |> Enum.filter(fn e -> e.usd_adjusted != nil end)
        |> Enum.min_by(fn e -> e.usd_adjusted end)

      assert result.iso_a3 == min_val.iso_a3
    end
  end

  describe "rankings_by_price/1" do
    test "returns entries with rank starting at 1" do
      entries = load_entries()
      ranked = Insights.rankings_by_price(entries)

      assert List.first(ranked).rank == 1
      assert List.last(ranked).rank == length(ranked)
    end

    test "ranks are sequential" do
      entries = load_entries()
      ranks = entries |> Insights.rankings_by_price() |> Enum.map(& &1.rank)

      assert ranks == Enum.to_list(1..length(ranks))
    end
  end

  describe "format_valuation/1" do
    test "formats positive values with + prefix" do
      assert Insights.format_valuation(0.123) == "+12.3%"
    end

    test "formats negative values" do
      assert Insights.format_valuation(-0.085) == "-8.5%"
    end

    test "formats nil as N/A" do
      assert Insights.format_valuation(nil) == "N/A"
    end

    test "formats zero" do
      assert Insights.format_valuation(0.0) == "+0.0%"
    end
  end

  describe "summary/1" do
    test "returns a map with all expected keys" do
      entries = load_entries()
      summary = Insights.summary(entries)

      assert Map.has_key?(summary, :most_expensive)
      assert Map.has_key?(summary, :cheapest)
      assert Map.has_key?(summary, :most_overvalued)
      assert Map.has_key?(summary, :most_undervalued)
      assert Map.has_key?(summary, :entry_count)
    end

    test "entry_count matches length of entries" do
      entries = load_entries()
      summary = Insights.summary(entries)

      assert summary.entry_count == length(entries)
    end
  end
end
