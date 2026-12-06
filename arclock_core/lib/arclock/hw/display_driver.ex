defmodule Arclock.HW.Display.Driver do
  @moduledoc "Ovladač displeje: zapíše 3 kódy (stovky, desítky, jednotky) na vodiče."
  @callback init(opts :: keyword) :: {:ok, state :: term}
  @callback write(state :: term, codes :: [0..15]) :: state :: term
end

defmodule Arclock.HW.Display.Sim do
  @moduledoc """
  Simulovaný displej pro vývoj na hostu. Volitelně posílá `{:display_codes, codes}`
  procesu z `notify:` (testy).
  """
  @behaviour Arclock.HW.Display.Driver
  require Logger

  @impl true
  def init(opts), do: {:ok, %{notify: Keyword.get(opts, :notify)}}

  @impl true
  def write(st, codes) do
    if st.notify, do: send(st.notify, {:display_codes, codes})
    Logger.debug("display #{inspect(codes)}")
    st
  end
end
