defmodule ArclockFirmware.PinReset do
  @moduledoc """
  Obnovení zapomenutého PINu USB flash diskem (technický návrh, kap. 8a).

  Po startu časomíry se až `@wait_ms` (20 s) hledá USB disk. Každý nalezený
  oddíl se připojí jen pro čtení (FAT/FAT32; exFAT a NTFS jádro neumí) a když
  obsahuje soubor `arclock-reset-pin`, PIN se nastaví na výchozí 5678.
  Ostatní nastavení i předvolby zůstanou. Potvrzení: 5 pípnutí bzučáku.

  Na disk se nic nezapisuje, takže soubor zůstane: dokud je disk zastrčený,
  obnoví se PIN při každém startu.
  """
  require Logger

  @file_name "arclock-reset-pin"
  @wait_ms 20_000
  @step_ms 1_000
  @mount_dir "/tmp/arclock-usb"

  def child_spec(opts),
    do: %{id: __MODULE__, start: {Task, :start_link, [fn -> run(opts) end]}, restart: :temporary}

  @doc "Hledá disk až do `wait_ms`; vrací `:reset`, `:no_file` nebo `:no_disk`."
  def run(opts \\ []) do
    sys_block = Keyword.get(opts, :sys_block, "/sys/block")
    mount = Keyword.get(opts, :mount, &mount_ro/2)
    on_reset = Keyword.get(opts, :on_reset, &reset/0)
    deadline = now() + Keyword.get(opts, :wait_ms, @wait_ms)
    loop(sys_block, mount, on_reset, deadline, Keyword.get(opts, :step_ms, @step_ms))
  end

  defp loop(sys_block, mount, on_reset, deadline, step) do
    case devices(sys_block) do
      [] ->
        if now() < deadline do
          Process.sleep(step)
          loop(sys_block, mount, on_reset, deadline, step)
        else
          :no_disk
        end

      devs ->
        if Enum.any?(
             devs,
             &(mount.(&1, fn dir -> File.exists?(Path.join(dir, @file_name)) end) == true)
           ) do
          on_reset.()
          :reset
        else
          Logger.info("USB disk bez souboru #{@file_name} – PIN beze změny")
          :no_file
        end
    end
  end

  @doc """
  Oddíly USB disků (`/dev/sda1`, …); disk bez tabulky oddílů jako celek (`/dev/sda`).
  SD karta je `mmcblk0`, proto se nebere.
  """
  def devices(sys_block \\ "/sys/block") do
    with {:ok, names} <- File.ls(sys_block) do
      for disk <- Enum.sort(names),
          String.starts_with?(disk, "sd"),
          dev <- parts(sys_block, disk) do
        "/dev/" <> dev
      end
    else
      _ -> []
    end
  end

  defp parts(sys_block, disk) do
    {:ok, entries} = File.ls(Path.join(sys_block, disk))

    case entries |> Enum.filter(&String.starts_with?(&1, disk)) |> Enum.sort() do
      [] -> [disk]
      parts -> parts
    end
  end

  # Připojí oddíl jen pro čtení, zavolá fun.(adresář) a odpojí.
  defp mount_ro(dev, fun) do
    File.mkdir_p!(@mount_dir)

    case System.cmd("/bin/mount", ["-t", "vfat", "-o", "ro", dev, @mount_dir],
           stderr_to_stdout: true
         ) do
      {_, 0} ->
        try do
          fun.(@mount_dir)
        after
          System.cmd("/bin/umount", [@mount_dir], stderr_to_stdout: true)
        end

      {out, _} ->
        Logger.info("USB disk #{dev} nelze připojit (FAT?): #{String.trim(out)}")
        false
    end
  end

  defp reset do
    Logger.warning("Soubor #{@file_name} na USB disku – PIN obnoven na výchozí")
    Arclock.Settings.reset_pin()
    Arclock.HW.Buzzer.play(5)
  end

  defp now, do: System.monotonic_time(:millisecond)
end
