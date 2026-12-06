defmodule Arclock.Core.MixProject do
  use Mix.Project

  def project do
    [
      app: :arclock_core,
      version: "0.1.0",
      elixir: "~> 1.20",
      start_permanent: Mix.env() == :prod,
      deps: deps()
    ]
  end

  def application do
    [
      extra_applications: [:logger, :crypto],
      mod: {Arclock.Core.Application, []}
    ]
  end

  defp deps do
    [
      {:phoenix_pubsub, "~> 2.1"}
    ]
  end
end
