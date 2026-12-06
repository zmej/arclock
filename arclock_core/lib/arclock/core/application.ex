defmodule Arclock.Core.Application do
  @moduledoc false
  use Application

  @impl true
  def start(_type, _args) do
    File.mkdir_p!(Arclock.Persist.data_dir())

    children = [
      {Phoenix.PubSub, name: Arclock.PubSub},
      Arclock.HW.Display,
      Arclock.HW.Buzzer,
      Arclock.Race.Server,
      # Po Race.Server: při startu čte volbu Wi-Fi a stav odpočtu.
      Arclock.Net.Wifi
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: Arclock.Core.Supervisor)
  end
end
