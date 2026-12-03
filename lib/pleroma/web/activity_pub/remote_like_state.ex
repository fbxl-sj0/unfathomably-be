# Project: Unfathomably ActivityPub interaction reconciliation
# File: remote_like_state.ex
# Purpose: Confirm current votes for peers reusing native Like identifiers.
# Responsibilities: Bind public native state to the exact actor and target.
# Does not authenticate activities, borrow credentials, or mutate local state.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.RemoteLikeState do
  @moduledoc false

  alias Pleroma.Activity
  alias Pleroma.HTTP.RemoteDocument

  # These reads only run when an older Undo makes an otherwise valid Like
  # ambiguous. Bound both response size and voter inspection independently.
  @maximum_voters 200
  @maximum_body_bytes 65_536
  @request_timeout 2_000
  @maximum_safe_uid 9_007_199_254_740_991

  @spec lookup(Activity.t(), (String.t() -> {:ok, map()} | {:error, term()})) ::
          :liked | :unliked | :unknown
  def lookup(activity, fetcher \\ &fetch_json/1)

  def lookup(
        %Activity{
          local: false,
          data: %{"type" => "Like", "id" => id, "actor" => actor, "object" => object}
        },
        fetcher
      )
      when is_binary(id) and is_binary(actor) and is_binary(object) and is_function(fetcher, 1) do
    with {:ok, origin, uid} <- native_actor(actor),
         true <- byte_size(object) <= 2_048,
         true <- id == actor <> "#activity/like/" <> component_encode(object),
         post_url <- origin <> "/api/v3/posts/" <> URI.encode_www_form(object),
         {:ok, %{"status" => %{"code" => "ok"}, "response" => %{} = post}} <-
           fetcher.(post_url),
         true <- post["pid"] == object and post["deleted"] in [0, false],
         {:ok, %{"status" => %{"code" => "ok"}, "response" => voters}} <-
           fetcher.(post_url <> "/voters") do
      voter_state(voters, uid)
    else
      _ -> :unknown
    end
  end

  def lookup(_activity, _fetcher), do: :unknown

  defp native_actor(actor) when byte_size(actor) <= 2_048 do
    with %URI{
           scheme: "https",
           host: host,
           port: 443,
           path: path,
           userinfo: nil,
           query: nil,
           fragment: nil
         } = uri <- URI.parse(actor),
         true <- is_binary(host) and host != "",
         [_, number] <- Regex.run(~r|\A/uid/([1-9][0-9]{0,15})\z|, path || ""),
         {uid, ""} <- Integer.parse(number),
         true <- uid <= @maximum_safe_uid do
      {:ok, URI.to_string(%{uri | path: nil}), uid}
    else
      _ -> :unknown
    end
  rescue
    URI.Error -> :unknown
  end

  defp native_actor(_actor), do: :unknown

  defp component_encode(value) do
    # Match encodeURIComponent, used by this native activity-ID format.
    URI.encode(value, &(URI.char_unreserved?(&1) or &1 in ~c"!'()*"))
  end

  defp voter_state(%{"showUpvotes" => true, "upvoteCount" => count, "upvoters" => voters}, uid)
       when is_integer(count) and count >= 0 and is_list(voters) do
    cond do
      length(voters) > @maximum_voters or count < length(voters) ->
        :unknown

      Enum.any?(voters, &(local_uid(&1) == uid)) ->
        :liked

      count == length(voters) and Enum.all?(voters, &identified_voter?/1) ->
        :unliked

      true ->
        # Absence from a hidden or partial list does not prove an unlike.
        :unknown
    end
  end

  defp voter_state(_voters, _uid), do: :unknown

  defp local_uid(%{"isLocal" => true, "uid" => uid}) when is_integer(uid) and uid > 0,
    do: uid

  defp local_uid(%{"isLocal" => true, "uid" => uid}) when is_binary(uid) do
    case Integer.parse(uid) do
      {number, ""} when number > 0 -> if Integer.to_string(number) == uid, do: number
      _ -> nil
    end
  end

  defp local_uid(_voter), do: nil

  defp identified_voter?(%{"isLocal" => false, "uid" => id}) when is_binary(id) do
    case URI.parse(id) do
      %URI{scheme: scheme, host: host, userinfo: nil}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        true

      _ ->
        false
    end
  end

  defp identified_voter?(voter), do: is_integer(local_uid(voter))

  defp fetch_json(url) do
    headers = [{"accept", "application/json"}, {"cache-control", "no-cache, no-store"}]

    options = [
      federation_policy: true,
      redirects: false,
      recv_timeout: @request_timeout,
      adapter: [max_body: @maximum_body_bytes]
    ]

    with {:ok, %{status: 200, body: body}} when is_binary(body) <-
           RemoteDocument.get(url, headers, options) do
      Jason.decode(body)
    else
      _ -> {:error, :unavailable}
    end
  end
end

# end of remote_like_state.ex
