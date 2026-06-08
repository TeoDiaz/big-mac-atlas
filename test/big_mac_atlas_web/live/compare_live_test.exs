defmodule BigMacAtlasWeb.CompareLiveTest do
  use BigMacAtlasWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  describe "mount" do
    test "renders compare page without countries selected", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/compare")

      assert has_element?(view, "#select-country-a")
      assert has_element?(view, "#select-country-b")
      assert has_element?(view, "#country-a-selector")
      assert has_element?(view, "#country-b-selector")
    end
  end

  describe "with countries selected via URL" do
    test "renders stats for both countries", %{conn: conn} do
      {:ok, _view, html} = live(conn, "/compare/USA/CHE")

      assert html =~ "United States"
      assert html =~ "Switzerland"
    end

    test "renders price diff callout when both countries selected", %{conn: conn} do
      {:ok, _view, html} = live(conn, "/compare/USA/CHE")

      assert html =~ "cheaper in"
    end

    test "renders comparison chart container", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/compare/USA/CHE")

      assert has_element?(view, "#compare-chart")
    end
  end

  describe "single country URL" do
    test "renders stat panel for country A only", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/compare/USA")

      assert has_element?(view, "#stats-a")
      html = render(view)
      assert html =~ "United States"
    end
  end
end
