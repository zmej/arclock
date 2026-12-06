defmodule Arclock.HW.Display do
  @moduledoc """
  Trojmístný displej. Drží naposledy požadovaný text a předává kódy ovladači
  (`Arclock.HW.Display.Driver`) – na hostu simulace, na Pi GPIO.

  Po startu pošle všem řadičům „888“ a po `display_init_ms` (2 s) zobrazí
  text, který mezitím přišel (inicializace řadičů jako ve v2).
  """
  use GenServer
  alias Arclock.HW.Encoding

  @test_step_ms 400
  @topic "display"

  @doc "Odběr změn displeje: zprávy `{:hw_display, text}`."
  def subscribe, do: Phoenix.PubSub.subscribe(Arclock.PubSub, @topic)

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: Keyword.get(opts, :name, __MODULE__))
  end

  @doc "Zobrazí text (zarovná se na 3 znaky)."
  def show(server \\ __MODULE__, text), do: GenServer.cast(server, {:show, text})

  @doc "Text, který displej právě ukazuje."
  def current(server \\ __MODULE__), do: GenServer.call(server, :current)

  @doc "Test displeje: postupně všechny znaky, pak zpět poslední text."
  def test(server \\ __MODULE__), do: GenServer.cast(server, :test)

  @impl true
  def init(opts) do
    driver =
      Keyword.get(
        opts,
        :driver,
        Application.get_env(:arclock_core, :display_driver, Arclock.HW.Display.Sim)
      )

    {:ok, drv} = driver.init(Keyword.get(opts, :driver_opts, []))

    init_ms =
      Keyword.get(opts, :init_ms, Application.get_env(:arclock_core, :display_init_ms, 2000))

    st = %{driver: driver, drv: drv, text: "   ", shown: nil, busy: true, test: nil}
    st = write(st, "888")
    Process.send_after(self(), :init_done, init_ms)
    {:ok, st}
  end

  @impl true
  def handle_cast({:show, text}, st) do
    st = %{st | text: Encoding.normalize(text)}
    {:noreply, if(st.busy, do: st, else: write(st, st.text))}
  end

  def handle_cast(:test, %{busy: true} = st), do: {:noreply, st}

  def handle_cast(:test, st) do
    send(self(), {:test_step, Encoding.chars()})
    {:noreply, %{st | busy: true, test: true}}
  end

  @impl true
  def handle_call(:current, _from, st), do: {:reply, st.shown, st}

  @impl true
  def handle_info(:init_done, st), do: {:noreply, write(%{st | busy: false}, st.text)}

  def handle_info({:test_step, []}, st),
    do: {:noreply, write(%{st | busy: false, test: nil}, st.text)}

  def handle_info({:test_step, [c | rest]}, st) do
    Process.send_after(self(), {:test_step, rest}, @test_step_ms)
    {:noreply, write(st, List.duplicate(c, 3) |> to_string())}
  end

  defp write(%{shown: text} = st, text), do: st

  defp write(st, text) do
    drv = st.driver.write(st.drv, Encoding.encode(text))
    text = Encoding.normalize(text)
    # Zrcadlo v prohlížeči ukazuje přesně to, co svítí (i „888“ a test znaků).
    Phoenix.PubSub.broadcast(Arclock.PubSub, @topic, {:hw_display, text})
    %{st | drv: drv, shown: text}
  end
end
