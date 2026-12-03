# Unfathomably remote-profile retention
# File: remote_actor_retention.ex
# Purpose: Preserve profile data while stored activity or resources reference it.
# Responsibilities: Perform indexed, late reference checks for actor cleanup.
# This file does not fetch actors, delete content or choose retention deadlines.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.Cron.RemoteActorRetention do
  @moduledoc false

  import Ecto.Query

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User

  def referenced?(%User{local: true}), do: true

  def referenced?(%User{ap_id: ap_id}) when is_binary(ap_id) and ap_id != "" do
    Activity
    |> where([activity], activity.actor == ^ap_id)
    |> Repo.exists?()
    |> case do
      true -> true
      false -> resource_references?(ap_id)
    end
  end

  def referenced?(_user), do: true

  defp resource_references?(ap_id) do
    scalar = [ap_id]
    embedded = [%{"id" => ap_id}]

    # The array concatenation and live-object predicate match the compact GIN
    # index. JSONB values are passed natively, not double-encoded strings.
    # Keep scalar, array and embedded actor references equally meaningful.
    Object
    |> where([object], fragment("(?->>'type') IS DISTINCT FROM 'Tombstone'", object.data))
    |> where(
      [object],
      fragment(
        """
        ('[]'::jsonb || COALESCE(?->'actor', '[]'::jsonb)
          || COALESCE(?->'attributedTo', '[]'::jsonb)
          || COALESCE(?->'owner', '[]'::jsonb)
          || COALESCE(?->'audience', '[]'::jsonb)) @> ?::jsonb
        OR
        ('[]'::jsonb || COALESCE(?->'actor', '[]'::jsonb)
          || COALESCE(?->'attributedTo', '[]'::jsonb)
          || COALESCE(?->'owner', '[]'::jsonb)
          || COALESCE(?->'audience', '[]'::jsonb)) @> ?::jsonb
        """,
        object.data,
        object.data,
        object.data,
        object.data,
        ^scalar,
        object.data,
        object.data,
        object.data,
        object.data,
        ^embedded
      )
    )
    |> Repo.exists?()
  end
end

# end of remote_actor_retention.ex
