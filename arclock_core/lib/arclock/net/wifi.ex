defmodule Arclock.Net.Wifi do
  @moduledoc """
  Vybírá, které Wi-Fi rozhraní vysílá síť ArcheryClock: USB adaptér s externí
  anténou, a když chybí nebo selže, vestavěná Wi-Fi Raspberry Pi (kap. 8.3).

  Rozhraní kontroluje každé `wifi_poll_ms` (2 s), takže na vytažení adaptéru
  reaguje do pár sekund. Návrat na znovu připojený adaptér počká, až skončí
  odpočet (`Arclock.Net.ApChoice.decide/5`). Stav rozesílá na téma `"wifi"`
  jako `{:wifi, status}`.
  """
  use GenServer
  require Logger
  alias Arclock.Net.ApChoice
  alias Arclock.Race.Server

  @topic "wifi"

  def start_link(opts \\ []), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

  def subscribe, do: Phoenix.PubSub.subscribe(Arclock.PubSub, @topic)

  @doc """
  `%{mode, active, active_usb, usb_present, pending}`: volba, vysílající rozhraní,
  zda je to USB adaptér, zda je adaptér připojený a zda čeká přepnutí na konec odpočtu.
  """
  def status, do: GenServer.call(__MODULE__, :status)

  @doc "Okamžitě znovu zkontroluje rozhraní (testy)."
  def poll, do: GenServer.call(__MODULE__, :poll)

  @impl true
  def init(opts) do
    driver =
      Keyword.get(
        opts,
        :driver,
        Application.get_env(:arclock_core, :wifi_driver, Arclock.Net.Wifi.Sim)
      )

    Server.subscribe()

    st = %{
      driver: driver,
      poll_ms: Application.get_env(:arclock_core, :wifi_poll_ms, 2000),
      mode: Server.settings().wifi_mode,
      running: Server.view_state().run != nil,
      ifaces: [],
      active: nil,
      pending: false,
      last: nil
    }

    send(self(), :poll)
    {:ok, st}
  end

  @impl true
  def handle_call(:status, _from, st), do: {:reply, status(st), st}

  def handle_call(:poll, _from, st) do
    st = evaluate(%{st | ifaces: st.driver.interfaces()})
    {:reply, status(st), st}
  end

  @impl true
  def handle_info(:poll, st) do
    Process.send_after(self(), :poll, st.poll_ms)
    {:noreply, evaluate(%{st | ifaces: st.driver.interfaces()})}
  end

  def handle_info({:race, view}, st) do
    running = view.run != nil

    if running == st.running,
      do: {:noreply, st},
      else: {:noreply, evaluate(%{st | running: running})}
  end

  # Změnu volby udělal rozhodčí – platí hned, i během odpočtu.
  def handle_info({:wifi_mode, mode}, st), do: {:noreply, evaluate(%{st | mode: mode}, true)}

  def handle_info(_other, st), do: {:noreply, st}

  defp evaluate(st, user \\ false) do
    st =
      case ApChoice.decide(st.ifaces, st.mode, st.active, st.running, user) do
        :keep -> %{st | pending: false}
        :defer -> %{st | pending: true}
        {:switch, ifname} -> switch(st, ifname)
      end

    publish(st)
  end

  defp switch(st, ifname) do
    # Nejdřív vypnout staré: obě rozhraní by měla stejnou adresu 192.168.4.1.
    if st.active && Enum.any?(st.ifaces, &(&1.ifname == st.active)),
      do: log_err(st.driver.stop_ap(st.active), "vypnutí AP na #{st.active}")

    if ifname do
      Logger.info("Wi-Fi: síť ArcheryClock vysílá #{describe(st, ifname)}")
      log_err(st.driver.start_ap(ifname), "spuštění AP na #{ifname}")
    else
      Logger.error("Wi-Fi: není žádné rozhraní pro síť ArcheryClock")
    end

    %{st | active: ifname, pending: false}
  end

  defp describe(st, ifname),
    do: if(usb?(st, ifname), do: "USB adaptér (#{ifname})", else: "vestavěná Wi-Fi (#{ifname})")

  defp usb?(st, ifname), do: Enum.any?(st.ifaces, &(&1.ifname == ifname and &1.usb))

  defp log_err(:ok, _what), do: :ok
  defp log_err(err, what), do: Logger.error("Wi-Fi: #{what} selhalo: #{inspect(err)}")

  defp status(st) do
    %{
      mode: st.mode,
      active: st.active,
      active_usb: st.active != nil and usb?(st, st.active),
      usb_present: Enum.any?(st.ifaces, & &1.usb),
      pending: st.pending
    }
  end

  defp publish(st) do
    s = status(st)
    if s != st.last, do: Phoenix.PubSub.broadcast(Arclock.PubSub, @topic, {:wifi, s})
    %{st | last: s}
  end
end
