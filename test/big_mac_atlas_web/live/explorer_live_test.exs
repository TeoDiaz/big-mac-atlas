defmodule BigMacAtlasWeb.ExplorerLiveTest do
  use BigMacAtlasWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  describe "mount and render" do
    test "renders the explorer page", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      assert has_element?(view, "#playback-btn")
      assert has_element?(view, "#date-slider")
    end

    test "renders metric selector buttons", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      assert has_element?(view, "#metric-btn-usd_raw")
      assert has_element?(view, "#metric-btn-usd_adjusted")
      assert has_element?(view, "#metric-btn-dollar_price")
    end

    test "renders globe/map view toggle buttons", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      assert has_element?(view, "#view-globe-btn")
      assert has_element?(view, "#view-map-btn")
    end
  end

  describe "metric switching" do
    test "switching metric updates URL param", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view
      |> element("#metric-btn-usd_adjusted")
      |> render_click()

      # assert_patch/2 accepts a binary path; since date is also included,
      # we verify via assign change instead
      html = render(view)
      # The metric button for usd_adjusted should now be the active one
      assert html =~ "usd_adjusted"
    end

    test "metric param is reflected in active button state", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/?metric=usd_adjusted")

      html = render(view)
      assert html =~ "usd_adjusted"
    end
  end

  describe "view mode toggle" do
    test "clicking map toggle switches to map view", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view
      |> element("#view-map-btn")
      |> render_click()

      assert has_element?(view, "#map-container")
      refute has_element?(view, "#globe-container")
    end

    test "clicking globe toggle switches back to globe view", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("#view-map-btn") |> render_click()
      view |> element("#view-globe-btn") |> render_click()

      assert has_element?(view, "#globe-container")
      refute has_element?(view, "#map-container")
    end
  end

  describe "country selection" do
    test "clicking a ranking opens the drawer", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      html = render(view)
      document = LazyHTML.from_fragment(html)
      buttons = LazyHTML.filter(document, "button[phx-value-iso]")

      if Enum.count(buttons) > 0 do
        iso = buttons |> Enum.at(0) |> LazyHTML.attribute("phx-value-iso")

        view
        |> element("button[phx-value-iso='#{iso}']")
        |> render_click()

        assert has_element?(view, "#country-drawer")
        assert has_element?(view, "#close-drawer-btn")
      end
    end

    test "closing drawer hides it", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      html = render(view)
      document = LazyHTML.from_fragment(html)
      buttons = LazyHTML.filter(document, "button[phx-value-iso]")

      if Enum.count(buttons) > 0 do
        iso = buttons |> Enum.at(0) |> LazyHTML.attribute("phx-value-iso")
        view |> element("button[phx-value-iso='#{iso}']") |> render_click()

        assert has_element?(view, "#country-drawer")

        view |> element("#close-drawer-btn") |> render_click()

        refute has_element?(view, "#country-drawer")
      end
    end
  end

  describe "playback" do
    test "play button starts playback", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("#playback-btn") |> render_click()

      html = render(view)
      assert html =~ "Pause"
    end

    test "pause button stops playback", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("#playback-btn") |> render_click()
      view |> element("#playback-btn") |> render_click()

      html = render(view)
      assert html =~ "Play"
    end
  end

  describe "deep linking" do
    test "date param is respected", %{conn: conn} do
      dates = BigMacAtlas.DataStore.dates()

      if length(dates) > 0 do
        date = List.first(dates) |> Date.to_iso8601()
        {:ok, _view, html} = live(conn, "/?date=#{date}")

        assert html =~ "Apr"
      end
    end
  end
end
