defmodule ArclockWeb.Presence do
  @moduledoc "Připojená zařízení a jejich role (Nastavení → Systém → Připojeno)."
  use Phoenix.Presence, otp_app: :arclock_ui, pubsub_server: Arclock.PubSub
end
