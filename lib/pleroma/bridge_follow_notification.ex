# Unfathomably BE
# ----------------
#
# File: bridge_follow_notification.ex
#
# Purpose:
#   Represent a real follow learned through a non-ActivityPub bridge in the
#   activity-backed notification system.
#
# Responsibilities:
#   - create one deterministic internal Follow record per bridged relationship
#   - keep that record non-local and non-federated
#   - deliver the normal follow notification through existing stream and push paths
#   - make retries and repair passes idempotent
#
# This file intentionally does NOT publish protocol events, create follow
# relationships, or crawl remote social graphs.

defmodule Pleroma.BridgeFollowNotification do
  alias Pleroma.Activity
  alias Pleroma.FollowingRelationship
  alias Pleroma.Notification
  alias Pleroma.Repo
  alias Pleroma.User

  @protocols [:atproto, :nostr]

  @spec ensure(atom(), User.t(), User.t(), String.t(), DateTime.t() | NaiveDateTime.t() | nil) ::
          {:ok, Notification.t() | nil} | {:error, term()}
  def ensure(protocol, follower, target, source_key, published_at \\ nil)

  def ensure(protocol, %User{} = follower, %User{local: true} = target, source_key, published_at)
      when protocol in @protocols and is_binary(source_key) do
    with false <- follower.id == target.id,
         %FollowingRelationship{state: :follow_accept} <-
           FollowingRelationship.get(follower, target),
         {:ok, activity} <-
           ensure_activity(protocol, follower, target, source_key, published_at) do
      {:ok, Notification.create_notification(activity, target, type: "follow", seen: false)}
    else
      true -> {:error, :self_follow}
      nil -> {:error, :relationship_not_found}
      %FollowingRelationship{} -> {:error, :relationship_not_accepted}
      error -> error
    end
  end

  def ensure(_protocol, _follower, _target, _source_key, _published_at),
    do: {:error, :invalid_bridge_follow}

  defp ensure_activity(protocol, follower, target, source_key, published_at) do
    id = activity_id(protocol, target.id, source_key)

    data = %{
      "actor" => follower.ap_id,
      "cc" => [],
      "id" => id,
      "object" => target.ap_id,
      "published" => normalize_published_at(published_at),
      "state" => "accept",
      "to" => [target.ap_id],
      "type" => "Follow",
      "unfathomably:bridgeOnly" => true,
      "unfathomably:bridgeProtocol" => Atom.to_string(protocol)
    }

    changeset =
      %Activity{
        actor: follower.ap_id,
        federated: false,
        local: false,
        recipients: [target.ap_id]
      }
      |> Activity.change(%{data: data, recipients: [target.ap_id]})

    case Repo.insert(changeset, on_conflict: :nothing) do
      {:ok, _activity} -> fetch_activity(id)
      {:error, _changeset} = error -> error
    end
  rescue
    error in Ecto.ConstraintError ->
      case fetch_activity(activity_id(protocol, target.id, source_key)) do
        {:ok, activity} -> {:ok, activity}
        _ -> {:error, error}
      end
  end

  defp fetch_activity(id) do
    case Activity.get_by_ap_id(id) do
      %Activity{} = activity -> {:ok, activity}
      nil -> {:error, :activity_not_persisted}
    end
  end

  defp activity_id(protocol, target_id, source_key) do
    digest =
      :crypto.hash(:sha256, "#{protocol}:#{target_id}:#{source_key}")
      |> Base.encode16(case: :lower)

    "urn:unfathomably:bridge-follow:#{digest}"
  end

  defp normalize_published_at(%DateTime{} = datetime), do: DateTime.to_iso8601(datetime)

  defp normalize_published_at(%NaiveDateTime{} = datetime) do
    datetime
    |> DateTime.from_naive!("Etc/UTC")
    |> DateTime.to_iso8601()
  end

  defp normalize_published_at(value) when is_binary(value) do
    case DateTime.from_iso8601(value) do
      {:ok, datetime, _offset} -> DateTime.to_iso8601(datetime)
      _ -> DateTime.utc_now() |> DateTime.to_iso8601()
    end
  end

  defp normalize_published_at(_value), do: DateTime.utc_now() |> DateTime.to_iso8601()
end

# end of bridge_follow_notification.ex
