defmodule BigMacAtlasWeb.Router do
  use BigMacAtlasWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {BigMacAtlasWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", BigMacAtlasWeb do
    pipe_through :browser

    live "/", ExplorerLive, :index
    live "/compare/:iso_a", CompareLive, :compare
    live "/compare/:iso_a/:iso_b", CompareLive, :compare
    live "/compare", CompareLive, :compare
    live "/story", StoryLive, :index
    get "/health", PageController, :health
  end

  # Other scopes may use custom stacks.
  # scope "/api", BigMacAtlasWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:big_mac_atlas, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: BigMacAtlasWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
