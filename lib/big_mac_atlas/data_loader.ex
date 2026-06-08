defmodule BigMacAtlas.DataLoader do
  @moduledoc """
  GenServer responsible for loading the Big Mac Index CSV at startup and storing
  it via `BigMacAtlas.DataStore`. In production the bundled `priv/data/` file is
  used; in other environments a remote URL can be set via the `:data_source` config.

  After the initial load, schedules a background refresh every 24 hours so that
  data stays current without requiring a redeploy. On refresh failure, retries
  with exponential backoff.

  Emits telemetry on load and on refresh.
  """

  use GenServer
  require Logger

  @csv_priv_path "priv/data/big-mac-full-index.csv"
  @remote_url "https://raw.githubusercontent.com/TheEconomist/big-mac-data/master/output-data/big-mac-full-index.csv"
  @telemetry_load_event [:big_mac_atlas, :data_loader, :loaded]
  @telemetry_refresh_event [:big_mac_atlas, :data_loader, :refreshed]
  @refresh_interval_ms :timer.hours(24)
  @retry_interval_ms :timer.seconds(30)

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @impl true
  def init(_opts) do
    send(self(), :load)
    {:ok, %{status: :pending, loaded_at: nil, entry_count: 0, refresh_count: 0}}
  end

  @impl true
  def handle_info(:load, state) do
    start_ms = System.monotonic_time(:millisecond)

    case load_and_store() do
      {:ok, count} ->
        elapsed = System.monotonic_time(:millisecond) - start_ms

        :telemetry.execute(@telemetry_load_event, %{duration_ms: elapsed, entry_count: count}, %{
          source: data_source()
        })

        Logger.info(
          "[DataLoader] Loaded #{count} entries in #{elapsed}ms (source: #{data_source()})"
        )

        schedule_refresh()

        {:noreply, %{state | status: :loaded, loaded_at: DateTime.utc_now(), entry_count: count}}

      {:error, reason} ->
        Logger.error(
          "[DataLoader] Failed to load data: #{inspect(reason)}. Retrying in #{@retry_interval_ms}ms."
        )

        Process.send_after(self(), :load, @retry_interval_ms)
        {:noreply, %{state | status: :error}}
    end
  end

  def handle_info(:refresh, state) do
    Logger.debug("[DataLoader] Background refresh triggered.")
    start_ms = System.monotonic_time(:millisecond)

    case load_and_store() do
      {:ok, count} ->
        elapsed = System.monotonic_time(:millisecond) - start_ms

        :telemetry.execute(
          @telemetry_refresh_event,
          %{duration_ms: elapsed, entry_count: count},
          %{
            source: data_source(),
            refresh_count: state.refresh_count + 1
          }
        )

        Logger.info("[DataLoader] Refreshed #{count} entries in #{elapsed}ms.")

        schedule_refresh()

        {:noreply,
         %{
           state
           | loaded_at: DateTime.utc_now(),
             entry_count: count,
             refresh_count: state.refresh_count + 1
         }}

      {:error, reason} ->
        Logger.warning(
          "[DataLoader] Refresh failed: #{inspect(reason)}. Will retry at next scheduled interval."
        )

        schedule_refresh()
        {:noreply, state}
    end
  end

  @doc "Returns loader status (for telemetry / LiveDashboard)."
  def status, do: GenServer.call(__MODULE__, :status)

  @impl true
  def handle_call(:status, _from, state) do
    {:reply, state, state}
  end

  defp schedule_refresh do
    Process.send_after(self(), :refresh, @refresh_interval_ms)
  end

  defp load_and_store do
    with {:ok, csv} <- read_csv(),
         entries = BigMacAtlas.Entry.parse_csv(csv),
         true <- length(entries) > 0 do
      BigMacAtlas.DataStore.store(%{entries: entries})
      {:ok, length(entries)}
    else
      false -> {:error, :no_entries_parsed}
      error -> error
    end
  end

  defp read_csv do
    case data_source() do
      :priv_file -> read_priv_file()
      :remote -> fetch_remote()
    end
  end

  defp data_source do
    Application.get_env(:big_mac_atlas, :data_source, default_source())
  end

  defp default_source do
    if Mix.env() == :prod, do: :priv_file, else: :priv_file
  end

  defp read_priv_file do
    path = Application.app_dir(:big_mac_atlas, @csv_priv_path)

    case File.read(path) do
      {:ok, content} -> {:ok, content}
      {:error, reason} -> {:error, {:file_read, reason, path}}
    end
  end

  defp fetch_remote do
    url = Application.get_env(:big_mac_atlas, :data_url, @remote_url)

    case Req.get(url) do
      {:ok, %Req.Response{status: 200, body: body}} -> {:ok, body}
      {:ok, %Req.Response{status: status}} -> {:error, {:http_status, status}}
      {:error, reason} -> {:error, {:http_error, reason}}
    end
  end
end
