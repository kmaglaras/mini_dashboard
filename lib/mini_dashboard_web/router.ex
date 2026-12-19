defmodule MiniDashboardWeb.Router do
  use MiniDashboardWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {MiniDashboardWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", MiniDashboardWeb do
    pipe_through :browser

    live "/", DashboardLive, :index
    get "/dataset/download", DatasetController, :download
  end

  # Other scopes may use custom stacks.
  # scope "/api", MiniDashboardWeb do
  #   pipe_through :api
  # end
end
