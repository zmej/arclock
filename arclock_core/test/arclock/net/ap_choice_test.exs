defmodule Arclock.Net.ApChoiceTest do
  use ExUnit.Case, async: true
  alias Arclock.Net.ApChoice

  @b %{ifname: "wlan0", usb: false}
  @u %{ifname: "wlan1", usb: true}

  test "auto: USB adaptér, jinak vestavěná" do
    assert ApChoice.target([@b, @u], :auto) == "wlan1"
    assert ApChoice.target([@b], :auto) == "wlan0"
    assert ApChoice.target([], :auto) == nil
  end

  test "jen vestavěná; když chybí, raději USB než nic" do
    assert ApChoice.target([@b, @u], :builtin) == "wlan0"
    assert ApChoice.target([@u], :builtin) == "wlan1"
  end

  test "vytažený adaptér: přepne hned, i během odpočtu" do
    assert ApChoice.decide([@b], :auto, "wlan1", true) == {:switch, "wlan0"}
  end

  test "znovu připojený adaptér: během odpočtu počká, jinak hned" do
    assert ApChoice.decide([@b, @u], :auto, "wlan0", true) == :defer
    assert ApChoice.decide([@b, @u], :auto, "wlan0", false) == {:switch, "wlan1"}
  end

  test "změna volby rozhodčím platí hned" do
    assert ApChoice.decide([@b, @u], :builtin, "wlan1", true, true) == {:switch, "wlan0"}
  end

  test "beze změny; start bez vysílání" do
    assert ApChoice.decide([@b, @u], :auto, "wlan1", true) == :keep
    assert ApChoice.decide([@b], :auto, nil, false) == {:switch, "wlan0"}
    assert ApChoice.decide([], :auto, "wlan0", false) == {:switch, nil}
  end
end
