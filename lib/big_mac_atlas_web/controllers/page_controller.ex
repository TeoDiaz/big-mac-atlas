defmodule BigMacAtlasWeb.PageController do
  use BigMacAtlasWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
