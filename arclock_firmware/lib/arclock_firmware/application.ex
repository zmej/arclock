defmodule ArclockFirmware.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children =
      [
        # Children for all targets
        # Starts a worker by calling: ArclockFirmware.Worker.start_link(arg)
        # {ArclockFirmware.Worker, arg},
      ] ++ target_children()

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: ArclockFirmware.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # List all child processes to be supervised
  if Mix.target() == :host do
    defp target_children() do
      [
        # Children that only run on the host during development or test.
        # In general, prefer using `config/host.exs` for differences.
        #
        # Starts a worker by calling: Host.Worker.start_link(arg)
        # {Host.Worker, arg},
      ]
    end
  else
    defp target_children() do
      [
        # Obnovení PINu USB flash diskem se souborem arclock-reset-pin
        ArclockFirmware.PinReset,
        # Wi-Fi bez úsporného režimu (jinak data pro prohlížeč uvíznou na sekundy)
        ArclockFirmware.WifiPowerSave
      ]
    end
  end
end
