defmodule ArclockWeb.Router do
  use ArclockWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {ArclockWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", ArclockWeb do
    pipe_through :browser

    live "/", ClockLive
  end

  # Other scopes may use custom stacks.
  # scope "/api", ArclockWeb do
  #   pipe_through :api
  # end
end
