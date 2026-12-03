# Project: Unfathomably native workflow qualification
# File: repository_query_probe.ex
# Purpose: Observe actual SQL issued by one test operation.
# Responsibilities: Correlated telemetry, bounded query text and reliable teardown.
# This helper does not mock SQL or observe background/other-process work.

defmodule Pleroma.RepositoryQueryProbe do
  @event [:pleroma, :repo, :query]
  # Query prefixes identify tables without retaining parameter values or
  # arbitrarily large generated statements in test evidence.
  @query_limit 4096

  def capture(operation) when is_function(operation, 0) do
    owner = self()
    reference = make_ref()
    handler = {__MODULE__, owner, reference}
    :ok = :telemetry.attach(handler, @event, &__MODULE__.handle_query/4, {owner, reference})

    try do
      result = operation.()
      {result, collect(reference, [])}
    after
      :telemetry.detach(handler)
      collect(reference, [])
    end
  end

  @doc false
  def handle_query(_event, _measurements, metadata, {owner, reference}) do
    # Telemetry invokes handlers in the emitting process. Filtering ownership
    # keeps concurrent ExUnit cases and background workers out of this budget.
    if self() == owner and metadata.repo == Pleroma.Repo do
      query = metadata.query

      send(
        owner,
        {reference, %{query: binary_part(query, 0, min(byte_size(query), @query_limit))}}
      )
    end
  end

  defp collect(reference, queries) do
    receive do
      {^reference, query} -> collect(reference, [query | queries])
    after
      0 -> Enum.reverse(queries)
    end
  end
end

# end of repository_query_probe.ex
