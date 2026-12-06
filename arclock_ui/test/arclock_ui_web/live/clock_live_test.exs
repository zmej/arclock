defmodule ArclockWeb.ClockLiveTest do
  use ArclockWeb.ConnCase
  import Phoenix.LiveViewTest

  test "zobrazí zrcadlo displeje a reaguje na změnu stavu", %{conn: conn} do
    {:ok, view, html} = live(conn, ~p"/")
    assert html =~ "Archery Clock gen3"
    assert view |> element("#mirror") |> render() =~ "A 1"

    send(view.pid, {:race, %{display: "C 7"}})
    assert view |> element("#mirror") |> render() =~ "C 7"
  end

  test "servisní povel projde na Race.Server", %{conn: conn} do
    {:ok, view, _} = live(conn, ~p"/")
    assert view |> element("button", "Pípnout 2×") |> render_click()
  end
end
