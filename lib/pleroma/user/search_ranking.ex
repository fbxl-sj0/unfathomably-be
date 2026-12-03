# Unfathomably account-search ranking continuity
# File: search_ranking.ex
# Purpose: retain bounded discovery hints across account-search pages.
# Does not cache account payloads or replace current SQL visibility checks.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.User.SearchRanking do
  alias Pleroma.Config
  alias Pleroma.Web.Endpoint

  @cachex Config.get([:cachex, :provider], Cachex)
  @cache :web_resp_cache
  @salt "account-search-ranking-v1"
  @max_age 300
  @maximum_ids 64

  def get(query, opts, discover) do
    binding = {
      opts[:for_user] && opts[:for_user].id,
      :crypto.hash(:sha256, query),
      opts[:limit] || 20,
      opts[:following] || false,
      opts[:resolve] || false,
      Enum.sort(opts[:capabilities] || [])
    }

    case opts[:ranking_token] do
      nil -> cached(binding, discover)
      token -> decode(token, binding)
    end
  end

  defp cached(binding, discover) do
    # Cache only discovery IDs, never rendered accounts. The existing cache
    # has an entry limit; explicit expiry also bounds legacy search sessions.
    result =
      @cachex.fetch(@cache, {__MODULE__, binding}, fn ->
        ids = discover.() |> Enum.uniq() |> Enum.take(@maximum_ids)
        {:commit, ids, ttl: :timer.seconds(@max_age)}
      end)

    case result do
      {status, ids} when status in [:ok, :commit, :ignore] ->
        encode(ids, binding)

      {:error, :no_cache} ->
        encode(discover.() |> Enum.uniq() |> Enum.take(@maximum_ids), binding)

      _ ->
        {:error, :ranking_unavailable}
    end
  end

  defp encode(ids, binding) do
    if valid_ids?(ids) do
      token = Phoenix.Token.encrypt(Endpoint, @salt, {binding, ids}, max_age: @max_age)
      {:ok, ids, token}
    else
      {:error, :ranking_unavailable}
    end
  end

  defp decode(token, binding) when is_binary(token) and byte_size(token) <= 8_192 do
    # Tokens are portable between HA nodes sharing the endpoint key. They
    # expire without keeping server-side sessions or exposing the hint IDs.
    case Phoenix.Token.decrypt(Endpoint, @salt, token, max_age: @max_age) do
      {:ok, {^binding, ids}} ->
        if valid_ids?(ids),
          do: {:ok, ids, token},
          else: {:error, :ranking_expired}

      _ ->
        {:error, :ranking_expired}
    end
  end

  defp decode(_token, _binding), do: {:error, :ranking_expired}

  defp valid_ids?(ids) when is_list(ids) do
    length(ids) <= @maximum_ids and
      Enum.all?(ids, &(is_binary(&1) and byte_size(&1) in 1..64))
  end

  defp valid_ids?(_ids), do: false
end

# end of search_ranking.ex
