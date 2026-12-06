import Config

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :arclock_ui, ArclockWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "xOhoh2uaSN+TT/Tbk8TA5nll1owN+W953/k32Kf3xcVkq4VeueOF8QbaNIErp/9J",
  server: false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true

# Jádro: data testů mimo pracovní adresář, bez 2s inicializace displeje.
config :arclock_core,
  data_dir: Path.expand("../_build/test_data", __DIR__),
  display_init_ms: 0
