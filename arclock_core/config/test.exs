import Config

config :arclock_core,
  data_dir: Path.expand("../_build/test_data", __DIR__),
  display_init_ms: 0

config :logger, level: :warning

# Wi-Fi se v testech kontroluje jen voláním Arclock.Net.Wifi.poll/0.
config :arclock_core, wifi_poll_ms: 3_600_000
