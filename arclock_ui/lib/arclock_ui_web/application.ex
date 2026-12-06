defmodule ArclockWeb.Application do
  # Webové rozhraní. PubSub, displej, bzučák a Race.Server spouští arclock_core.
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      ArclockWeb.Telemetry,
      ArclockWeb.Presence,
      ArclockWeb.Endpoint
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: ArclockWeb.Supervisor)
  end

  @impl true
  def config_change(changed, _new, removed) do
    ArclockWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
