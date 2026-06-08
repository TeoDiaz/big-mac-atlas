defmodule BigMacAtlasWeb.PageController do
  use BigMacAtlasWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end

  def health(conn, _params) do
    status = if BigMacAtlas.DataStore.loaded?(), do: "ok", else: "loading"
    json(conn, %{status: status, loaded_at: BigMacAtlas.DataStore.loaded_at()})
  end
end
