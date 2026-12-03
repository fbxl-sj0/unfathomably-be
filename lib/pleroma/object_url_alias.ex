# Unfathomably native object URL aliases
# ---------------------------------------
# File: object_url_alias.ex
# Purpose: Remember a verified human URL for a canonical ActivityPub object.
# Responsibilities: Bound same-host aliases and expire old fetch proofs.
# This file intentionally does not fetch objects or decide who may view them.

defmodule Pleroma.ObjectUrlAlias do
  use Ecto.Schema

  import Ecto.Query

  alias Pleroma.Object
  alias Pleroma.Repo

  @maximum_url_bytes 2_048
  @max_age_seconds 7 * 24 * 60 * 60

  schema "object_url_aliases" do
    field(:url, :string)
    field(:object_ap_id, :string)
    field(:verified_at, :utc_datetime_usec)
    timestamps(type: :utc_datetime_usec)
  end

  @doc "Returns the stored object only while the verified URL binding is fresh."
  def get_fresh_object(url) when is_binary(url) and byte_size(url) <= @maximum_url_bytes do
    cutoff = DateTime.add(DateTime.utc_now(), -@max_age_seconds, :second)

    __MODULE__
    |> where([binding], binding.url == ^url and binding.verified_at >= ^cutoff)
    |> select([binding], binding.object_ap_id)
    |> Repo.one()
    |> case do
      object_ap_id when is_binary(object_ap_id) ->
        # Cache replication is best-effort, so a node-local snapshot may keep
        # a public audience after the stored object has been restricted.
        Object.get_by_ap_id(object_ap_id)

      _ ->
        nil
    end
  end

  def get_fresh_object(_url), do: nil

  @doc "Stores an alias only after normal object fetching and validation succeeded."
  def remember(url, %Object{data: %{"id" => object_ap_id}})
      when is_binary(url) and is_binary(object_ap_id) and
             byte_size(url) <= @maximum_url_bytes and
             byte_size(object_ap_id) <= @maximum_url_bytes do
    if url != object_ap_id and same_http_host?(url, object_ap_id) do
      now = DateTime.utc_now()

      %__MODULE__{url: url, object_ap_id: object_ap_id, verified_at: now}
      |> Repo.insert(
        on_conflict: [set: [object_ap_id: object_ap_id, verified_at: now, updated_at: now]],
        conflict_target: :url
      )
    else
      :ok
    end
  end

  def remember(_url, _object), do: :ok

  defp same_http_host?(first, second) do
    case {http_host(first), http_host(second)} do
      {host, host} when is_binary(host) -> true
      _ -> false
    end
  end

  defp http_host(url) do
    case URI.parse(url) do
      %URI{scheme: scheme, host: host, userinfo: nil}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        String.downcase(host)

      _ ->
        nil
    end
  end
end

# end of object_url_alias.ex
