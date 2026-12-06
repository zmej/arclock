import Config

config :arclock_core,
  data_dir: Path.expand("../_build/test_data", __DIR__),
  display_init_ms: 0

config :logger, level: :warning
