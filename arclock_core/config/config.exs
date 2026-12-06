import Config

# Ovladače hardwaru. Na hostu simulace; firmware (arclock_firmware/config/target.exs)
# je přepíše na GPIO ovladače.
config :arclock_core,
  display_driver: Arclock.HW.Display.Sim,
  buzzer_driver: Arclock.HW.Buzzer.Sim,
  # Adresář pro presets.etf, settings.etf, position.etf. Na Pi /data/arclock.
  data_dir: Path.expand("../_data", __DIR__),
  # Inicializace řadičů číslic: „888“ po tuto dobu (ms).
  display_init_ms: 2000

import_config "#{config_env()}.exs"
