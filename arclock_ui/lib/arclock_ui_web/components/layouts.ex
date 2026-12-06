defmodule ArclockWeb.Layouts do
  @moduledoc "Kořenová šablona stránky (`layouts/root.html.heex`)."
  use ArclockWeb, :html

  embed_templates "layouts/*"
end
