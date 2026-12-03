# Unfathomably ActivityPub
# File: outbox_count_boundary.ex
# Purpose: Bound how long a collection response waits for optional count metadata.
# Responsibilities: Supervised task lifetime and privacy-safe failure diagnostics.
# Does not calculate totals, cache results, fetch content or alter visibility.

defmodule Pleroma.Web.ActivityPub.OutboxCountBoundary do
  @moduledoc """
  Waits briefly for exact outbox metadata without blocking collection discovery.

  The loader may wait on an existing Cachex Courier calculation. Stopping this
  waiter does not own or cancel that shared calculation; its database budget
  must be enforced separately. A missing result is unknown, never a zero count.
  """

  require Logger

  # Counts are optional collection metadata, not a prerequisite for its page link.
  @wait_milliseconds 250

  def run(loader, timeout \\ @wait_milliseconds)

  def run(loader, timeout)
      when is_function(loader, 0) and is_integer(timeout) and timeout >= 0 and timeout <= 1_000 do
    task = Task.Supervisor.async_nolink(Pleroma.TaskSupervisor, fn -> load(loader) end)

    # A completion can race the deadline. shutdown/2 collects that result or
    # terminates only our waiter, without linking its failure to the HTTP caller.
    result = Task.yield(task, timeout) || Task.shutdown(task, :brutal_kill)
    total(result)
  rescue
    error ->
      Logger.warning("Outbox count waiter unavailable (#{inspect(error.__struct__)})")
      nil
  catch
    :exit, _reason ->
      Logger.warning("Outbox count waiter unavailable (exit)")
      nil
  end

  def run(_loader, _timeout), do: nil

  defp load(loader) do
    {:ok, loader.()}
  rescue
    error ->
      Logger.warning("Outbox count boundary loader failed (#{inspect(error.__struct__)})")
      {:error, :unavailable}
  catch
    kind, _reason when kind in [:exit, :throw] ->
      Logger.warning("Outbox count boundary loader failed (#{kind})")
      {:error, :unavailable}
  end

  defp total({:ok, {:ok, value}}) when is_integer(value) and value >= 0, do: value
  # The shared loader already records this failure. Cached failure markers
  # must not generate another warning for each reader during the cooldown.
  defp total({:ok, {:ok, {:error, :outbox_total_unavailable}}}), do: nil
  defp total({:ok, {:error, :unavailable}}), do: nil
  defp total(nil), do: nil

  defp total(_result) do
    # Never log a loader payload: it can contain query parameters or user data.
    Logger.warning("Outbox count boundary returned unavailable metadata")
    nil
  end
end

# end of outbox_count_boundary.ex
