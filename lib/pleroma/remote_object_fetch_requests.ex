# Unfathomably stored-object fetch planning
# File: remote_object_fetch_requests.ex
# Purpose: Queue one stored object's missing quote and explicit replies together.
# Owns bounded-depth reference selection and atomic scheduling, not hydration.
# Does not change audiences, authorize quotes, fetch peers or emit statuses.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.RemoteObjectFetchRequests do
  @moduledoc "Plans related stored-object fetches before acquiring queue locks."

  alias Pleroma.Object
  alias Pleroma.QuoteHydration
  alias Pleroma.Web.Federator
  alias Pleroma.Workers.RemoteFetcherWorker
  alias Pleroma.Workers.RemoteFetchScheduler

  def enqueue(%Object{} = object, quote_counted?, depth) do
    quote = QuoteHydration.fetch_request(object, quote_counted?, depth)
    requests = List.wrap(quote) ++ reply_requests(object, depth)
    result = RemoteFetcherWorker.enqueue_many(requests)
    log_quote(quote, result)
    result
  end

  defp reply_requests(%Object{data: %{"replies" => replies}}, depth) when is_list(replies) do
    if Federator.allowed_thread_distance?(depth) do
      replies
      |> Enum.map(&reply_identifier/1)
      |> Enum.filter(&RemoteFetchScheduler.valid_identifier?/1)
      |> Enum.uniq()
      |> Enum.map(fn id ->
        {"fetch_remote", %{"id" => id, "depth" => depth, "thread" => true}}
      end)
    else
      []
    end
  end

  defp reply_requests(_object, _depth), do: []

  defp reply_identifier(id) when is_binary(id), do: id
  defp reply_identifier(%{"id" => id}) when is_binary(id), do: id
  defp reply_identifier(_invalid), do: nil

  defp log_quote(nil, _result), do: :ok
  defp log_quote(_quote, {:ok, [job | _]}), do: QuoteHydration.log_enqueue({:ok, job})
  defp log_quote(_quote, error), do: QuoteHydration.log_enqueue(error)
end

# end of remote_object_fetch_requests.ex
