import Config

# Use shoehorn to start the main application. See the shoehorn
# library documentation for more control in ordering how OTP
# applications are started and handling failures.

config :shoehorn, init: [:nerves_runtime, :nerves_pack]

# Enable the system startup guard to check that all OTP applications
# started. If they didn't and you're on a Nerves system that supports
# test runs of new firmware, the firmware will automatically roll
# back to the previous version. Delete this if implementing your own
# way of validating that firmware is good.
config :nerves_runtime, startup_guard_enabled: true

# Erlinit can be configured without a rootfs_overlay. See
# https://github.com/nerves-project/erlinit/ for more information on
# configuring erlinit.

# Advance the system clock on devices without a real-time clock.
config :nerves, :erlinit, update_clock: true

# Default to not starting so that the console logger isn't started. See
# runtime.exs for logger configuration.
config :logger, :default_handler, false

# Configure the device for SSH IEx prompt access and firmware updates
#
# * See https://nerves-ssh.hexdocs.pm/readme.html for general SSH configuration
# * See https://ssh-subsystem-fwup.hexdocs.pm/readme.html for firmware updates

keys =
  System.user_home!()
  |> Path.join(".ssh/id_{rsa,ecdsa,ed25519}.pub")
  |> Path.wildcard()

if keys == [],
  do:
    Mix.raise("""
    No SSH public keys found in ~/.ssh. An ssh authorized key is needed to
    log into the Nerves device and update firmware on it using ssh.
    See your project's config.exs for this error message.
    """)

config :nerves_ssh,
  authorized_keys: Enum.map(keys, &File.read!/1)

# ---------------------------------------------------------------------------
# Archery Clock gen3
# ---------------------------------------------------------------------------

# Hardware beze změny z v2 (číslování BCM). Číslice: stovky, desítky, jednotky;
# u každé vodiče a, b, c, d. GPIO 9/10/11 jsou piny SPI0 → SPI musí být vypnuté
# (viz poznámka o config.txt níže).
config :arclock_firmware,
  digit_pins: [[4, 17, 27, 22], [10, 9, 11, 5], [6, 13, 19, 26]],
  buzzer_pin: 21

config :arclock_core,
  display_driver: ArclockFirmware.GPIODisplay,
  buzzer_driver: ArclockFirmware.GPIOBuzzer,
  data_dir: "/data/arclock",
  display_init_ms: 2000

# Webové rozhraní na portu 80, adresa http://192.168.4.1 nebo http://casomira
config :arclock_ui, ArclockWeb.Endpoint,
  url: [host: "casomira"],
  http: [ip: {0, 0, 0, 0}, port: 80],
  check_origin: false,
  # Časomíra běží jen na HTTP ve vlastní síti; prod.exs z arclock_ui zapíná
  # přesměrování na HTTPS, které by stránku na Pi znefunkčnilo.
  force_ssl: false,
  server: true,
  code_reloader: false,
  # Klíč pro podpis relací (PIN ovládajícího). Nový klíč při každém sestavení
  # = po aktualizaci firmwaru je nutné zadat PIN znovu.
  secret_key_base:
    System.get_env("SECRET_KEY_BASE") || Base.encode64(:crypto.strong_rand_bytes(48))

# TODO (krok 5): vlastní config.txt pro nerves_system_rpi3 – systém má
# `dtparam=spi=on`, potřebujeme `dtparam=spi=off` (GPIO 9/10/11) a
# `dtoverlay=disable-wifi` (vestavěná Wi-Fi vypnutá, AP na USB adaptéru
# s externí anténou). Řeší se kopií fwup.conf ze systému a
#   config :nerves, :firmware, fwup_conf: "config/rpi3/fwup.conf"

# Síť: Wi-Fi přístupový bod ArcheryClock, 192.168.4.1/24, DHCP a DNS
# (všechna jména → 192.168.4.1, takže funguje http://casomira).
# Výchozí heslo „whiteblinkingdot“; změna v Nastavení přibude v kroku 5.
#
# Rozhraní přístupového bodu: "wlan0" (USB adaptér při vypnuté vestavěné
# Wi-Fi), "wlan1" (USB adaptér vedle vestavěné).
ap_ifname = "wlan0"

config :vintage_net,
  regulatory_domain: "CZ",
  config: [
    {"usb0", %{type: VintageNetDirect}},
    {"eth0", %{type: VintageNetEthernet, ipv4: %{method: :dhcp}}},
    {ap_ifname,
     %{
       type: VintageNetWiFi,
       vintage_net_wifi: %{
         networks: [
           %{
             mode: :ap,
             ssid: "ArcheryClock",
             key_mgmt: :wpa_psk,
             psk: System.get_env("ARCLOCK_WIFI_PSK", "whiteblinkingdot")
           }
         ]
       },
       ipv4: %{method: :static, address: "192.168.4.1", prefix_length: 24},
       dhcpd: %{start: "192.168.4.10", end: "192.168.4.250"},
       dnsd: %{records: [{"casomira", "192.168.4.1"}]}
     }}
  ]

config :mdns_lite,
  # The `hosts` key specifies what hostnames mdns_lite advertises.  `:hostname`
  # advertises the device's hostname.local. For the official Nerves systems, this
  # is "nerves-<4 digit serial#>.local".  The `"nerves"` host causes mdns_lite
  # to advertise "nerves.local" for convenience. If more than one Nerves device
  # is on the network, it is recommended to delete "nerves" from the list
  # because otherwise any of the devices may respond to nerves.local leading to
  # unpredictable behavior.

  hosts: [:hostname, "nerves"],
  ttl: 120,

  # Advertise the following services over mDNS.
  services: [
    %{
      protocol: "ssh",
      transport: "tcp",
      port: 22
    },
    %{
      protocol: "sftp-ssh",
      transport: "tcp",
      port: 22
    },
    %{
      protocol: "epmd",
      transport: "tcp",
      port: 4369
    }
  ]

# Import target specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
# Uncomment to use target specific configurations

# import_config "#{Mix.target()}.exs"
