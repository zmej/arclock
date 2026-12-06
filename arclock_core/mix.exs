defmodule Arclock.Core.MixProject do
  use Mix.Project

  def project do
    [
      app: :arclock_core,
      version: "0.1.0",
      elixir: "~> 1.20",
      elixirc_paths: if(Mix.env() == :test, do: ["lib", "test/support"], else: ["lib"]),
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      aliases: [test: [&clean_test_data/1, "test"]]
    ]
  end

  def application do
    [
      extra_applications: [:logger, :crypto],
      mod: {Arclock.Core.Application, []}
    ]
  end

  # Testy začínají bez uložených dat z minulého běhu (Race.Server je načítá při startu).
  defp clean_test_data(_), do: File.rm_rf!(Path.expand("_build/test_data", __DIR__))

  defp deps do
    [
      {:phoenix_pubsub, "~> 2.1"},
      {:stream_data, "~> 1.1", only: :test}
    ]
  end
end
