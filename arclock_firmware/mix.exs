defmodule ArclockFirmware.MixProject do
  use Mix.Project

  @app :arclock_firmware
  # Jedno číslo verze pro celý projekt: soubor VERSION v kořeni repozitáře.
  @version File.read!(Path.expand("../VERSION", __DIR__)) |> String.trim()
  @all_targets [:rpi3]

  def project do
    [
      app: @app,
      version: @version,
      elixir: "~> 1.20",
      elixirc_paths: elixirc_paths(Mix.target()),
      # Program priv/wifi_ps v C (jen pro Pi), viz Makefile.
      compilers: [:elixir_make | Mix.compilers()],
      make_clean: ["clean"],
      archives: [nerves_bootstrap: "~> 1.17"],
      listeners: listeners(Mix.target(), Mix.env()),
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      releases: [{@app, release()}]
    ]
  end

  # lib_target/ používá VintageNet, který je jen v sestavení pro Pi.
  defp elixirc_paths(:host), do: ["lib"]
  defp elixirc_paths(_target), do: ["lib", "lib_target"]

  # Run "mix help compile.app" to learn about applications.
  def application do
    [
      extra_applications: [:logger, :runtime_tools],
      mod: {ArclockFirmware.Application, []}
    ]
  end

  def cli do
    [preferred_targets: [run: :host, test: :host]]
  end

  # Run "mix help deps" to learn about dependencies.
  defp deps do
    [
      # Dependencies for all targets
      {:nerves, "~> 1.13", runtime: false},
      {:elixir_make, "~> 0.10", runtime: false},

      # Časomíra: webové rozhraní (a přes něj arclock_core)
      {:arclock_ui, path: "../arclock_ui", env: Mix.env()},
      {:circuits_gpio, "~> 2.1"},
      # Testovací závislost arclock_ui (ta se kompiluje se stejným MIX_ENV).
      {:lazy_html, ">= 0.1.0", only: :test},
      {:shoehorn, "~> 0.9.1"},
      {:logger_backends, "~> 1.0"},
      {:ring_logger, "~> 0.11.0"},
      {:toolshed, "~> 0.5.0"},

      # Allow Nerves.Runtime on host to support development, testing and CI.
      # See config/host.exs for usage.
      {:nerves_runtime, "~> 0.13.12"},

      # Dependencies for all targets except :host
      {:nerves_pack, "~> 0.7.1", targets: @all_targets},

      # Dependencies for specific targets
      # NOTE: It's generally low risk and recommended to follow minor version
      # bumps to Nerves systems. Since these include Linux kernel and Erlang
      # version updates, please review their release notes in case
      # changes to your application are needed.
      {:nerves_system_rpi3, "~> 2.2", runtime: false, targets: :rpi3}
    ]
  end

  def release do
    [
      overwrite: true,
      # Erlang distribution is not started automatically.
      # See https://nerves-pack.hexdocs.pm/readme.html#erlang-distribution
      cookie: "#{@app}_cookie",
      include_erts: &Nerves.Release.erts/0,
      steps: [&Nerves.Release.init/1, :assemble],
      strip_beams: Mix.env() == :prod or [keep: ["Docs"]]
    ]
  end

  # Uncomment the following line if using Phoenix > 1.8.
  # defp listeners(:host, :dev), do: [Phoenix.CodeReloader]
  defp listeners(_, _), do: []
end
