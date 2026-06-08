defmodule BigMacAtlasWeb.PageControllerTest do
  use BigMacAtlasWeb.ConnCase

  import Phoenix.LiveViewTest

  test "GET / renders the explorer LiveView", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/")

    assert html =~ "Big Mac Atlas"
  end

  test "GET /health returns ok when data is loaded", %{conn: conn} do
    conn = get(conn, ~p"/health")
    body = json_response(conn, 200)

    assert Map.has_key?(body, "status")
  end
end
