defmodule BigMacAtlas.EntryTest do
  use ExUnit.Case, async: true

  alias BigMacAtlas.Entry

  @fixture_path Path.join([__DIR__, "..", "fixtures", "big-mac-fixture.csv"])

  describe "parse_csv/1" do
    test "parses all valid rows from fixture" do
      csv = File.read!(@fixture_path)
      entries = Entry.parse_csv(csv)

      assert length(entries) > 0
    end

    test "parses date field correctly" do
      csv = File.read!(@fixture_path)
      [first | _] = Entry.parse_csv(csv)

      assert %Date{year: 2000, month: 4, day: 1} = first.date
    end

    test "parses iso_a3 trimmed" do
      csv = File.read!(@fixture_path)
      entries = Entry.parse_csv(csv)
      isos = Enum.map(entries, & &1.iso_a3)

      assert "ARG" in isos
      assert "USA" in isos
      assert "CHE" in isos
    end

    test "parses dollar_price as float" do
      csv = File.read!(@fixture_path)
      entries = Entry.parse_csv(csv)
      arg = Enum.find(entries, fn e -> e.iso_a3 == "ARG" && e.date.year == 2000 end)

      assert_in_delta arg.dollar_price, 2.5, 0.001
    end

    test "handles missing optional fields as nil" do
      csv = File.read!(@fixture_path)
      entries = Entry.parse_csv(csv)
      usa_2024 = Enum.find(entries, fn e -> e.iso_a3 == "USA" && e.date.year == 2024 end)

      assert usa_2024 != nil
      assert usa_2024.dollar_price > 0
    end

    test "ignores rows with invalid data" do
      invalid_csv = """
      date,iso_a3,currency_code,name,local_price,dollar_ex,dollar_price,USD_raw,EUR_raw,GBP_raw,JPY_raw,CNY_raw,GDP_bigmac,adj_price,USD_adjusted,EUR_adjusted,GBP_adjusted,JPY_adjusted,CNY_adjusted
      not-a-date,USA,USD,United States,5.58,1,5.58,0.0,,,,,,,,,,
      """

      entries = Entry.parse_csv(invalid_csv)
      assert entries == []
    end

    test "returns empty list for header-only CSV" do
      header_only =
        "date,iso_a3,currency_code,name,local_price,dollar_ex,dollar_price,USD_raw,EUR_raw,GBP_raw,JPY_raw,CNY_raw,GDP_bigmac,adj_price,USD_adjusted,EUR_adjusted,GBP_adjusted,JPY_adjusted,CNY_adjusted\n"

      assert Entry.parse_csv(header_only) == []
    end
  end

  describe "metric_value/2" do
    setup do
      csv = File.read!(@fixture_path)
      [entry | _] = Entry.parse_csv(csv)
      {:ok, entry: entry}
    end

    test "returns dollar_price for :dollar_price", %{entry: entry} do
      assert Entry.metric_value(entry, :dollar_price) == entry.dollar_price
    end

    test "returns usd_raw for :usd_raw", %{entry: entry} do
      assert Entry.metric_value(entry, :usd_raw) == entry.usd_raw
    end

    test "returns usd_adjusted for :usd_adjusted", %{entry: entry} do
      assert Entry.metric_value(entry, :usd_adjusted) == entry.usd_adjusted
    end

    test "returns nil for unknown metric", %{entry: entry} do
      assert Entry.metric_value(entry, :unknown) == nil
    end
  end
end
