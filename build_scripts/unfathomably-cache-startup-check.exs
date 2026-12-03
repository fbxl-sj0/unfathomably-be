# Unfathomably BE - unfathomably-cache-startup-check.exs
# Purpose: Exercise a peer recovery request at actual application startup.
# Responsibilities: Private-fixture guards, cache ordering and recovery readiness.
# Does not run against production, change SQL schemas or publish test content.

defmodule Unfathomably.CacheStartupCheck do
  @moduledoc false
  @caches [:user_cache, :object_cache, :following_cache, :web_resp_cache]

  def run do
    unless Mix.env() in [:dev, :test] and
             System.get_env("UNFATHOMABLY_QA_CACHE_STARTUP") == "isolated" do
      raise "Cache startup qualification requires an explicitly isolated dev/test fixture"
    end

    database = Pleroma.Repo.config()[:database]
    host = Pleroma.Config.get([Pleroma.Web.Endpoint, :url, :host])

    unless is_binary(database) and String.contains?(database, "smoke") and
             is_binary(host) and String.ends_with?(host, ".test") do
      raise "Cache startup qualification refuses non-fixture database or endpoint"
    end

    if Process.whereis(Pleroma.Supervisor) do
      raise "Run the startup qualification with mix run --no-start"
    end

    parent = self()
    deadline = System.monotonic_time(:millisecond) + 60_000

    {observer, monitor} =
      spawn_monitor(fn ->
        wait_for_recovery(deadline)
        missing = Enum.reject(@caches, &is_pid(Process.whereis(&1)))
        result = Pleroma.CacheRecovery.recover()
        send(parent, {:cache_startup_checked, self(), missing, result})
      end)

    {:ok, _applications} = Application.ensure_all_started(:pleroma)

    receive do
      {:cache_startup_checked, ^observer, [], :ok} ->
        unless Pleroma.CacheRecovery.ready?(), do: raise("Cache recovery remained unavailable")
        Process.demonitor(monitor, [:flush])
        IO.puts("NATIVE_CACHE_STARTUP_RESULT caches_before_recovery=passed peer_request=passed")

      {:cache_startup_checked, ^observer, missing, result} ->
        raise "Premature recovery: missing=#{inspect(missing)} result=#{inspect(result)}"

      {:DOWN, ^monitor, :process, ^observer, reason} ->
        raise "Startup observer failed: #{inspect(reason)}"
    after
      65_000 -> raise "Startup recovery observation timed out"
    end
  end

  defp wait_for_recovery(deadline) do
    cond do
      is_pid(Process.whereis(Pleroma.CacheRecovery)) ->
        :ok

      System.monotonic_time(:millisecond) >= deadline ->
        raise "Recovery worker did not start"

      true ->
        Process.sleep(1)
        wait_for_recovery(deadline)
    end
  end
end

Unfathomably.CacheStartupCheck.run()
# end of unfathomably-cache-startup-check.exs
