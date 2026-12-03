# Unfathomably BE
# ----------------
#
# File: test/pleroma/workers/atproto_follower_sync_worker_test.exs
#
# Purpose:
#   Verify selective Bluesky follower reconciliation for managed accounts.
#
# Responsibilities:
#   - import an AppView follower as an AT identity and local relationship
#   - retain bridge ownership metadata without creating protocol activities
#   - remove the owned relationship after a complete empty refresh
#
# This file intentionally does NOT contact Bluesky or consume a relay firehose.

defmodule Pleroma.Workers.ATProtoFollowerSyncWorkerTest do
  use Pleroma.DataCase

  import Ecto.Query
  import Pleroma.Factory
  import Tesla.Mock

  alias Pleroma.Activity
  alias Pleroma.ATProto.Identities
  alias Pleroma.ATProto.Link
  alias Pleroma.ATProto.Subscription
  alias Pleroma.FollowingRelationship
  alias Pleroma.Notification
  alias Pleroma.Repo
  alias Pleroma.Workers.ATProtoFollowerSyncWorker

  @target_did "did:plc:hzab2nfrr7pdbvl4zv72kozc"
  @target_handle "target.social.fbxl.net"
  @follower_did "did:plc:tkspefzlu72575kljanhe3uj"
  @follower_handle "follower.example.com"
  @appview "https://public.api.bsky.app"
  @plc_url "https://plc.directory/#{URI.encode(@follower_did)}"

  setup do
    clear_config([Pleroma.ATProto, :enabled], true)
    clear_config([Pleroma.ATProto, :appview_url], @appview)
    clear_config([Pleroma.ATProto, :follower_sync_max_pages], 2)

    target = insert(:user, nickname: "target")

    link =
      %Link{}
      |> Link.changeset(%{
        user_id: target.id,
        did: @target_did,
        handle: @target_handle,
        pds_url: "https://pds.fbxl.net",
        access_token_ciphertext: "encrypted-access",
        refresh_token_ciphertext: "encrypted-refresh",
        session_updated_at: DateTime.utc_now(),
        managed: true,
        auth_method: "password"
      })
      |> Repo.insert!()

    mode = start_supervised!({Agent, fn -> :follow end})

    mock(fn env ->
      case env.url do
        "#{@appview}/xrpc/app.bsky.graph.getFollowers" ->
          assert {"actor", @target_did} in env.query
          assert {"limit", 100} in env.query

          case Agent.get(mode, & &1) do
            :follow ->
              json(%{
                "followers" => [
                  %{
                    "did" => @follower_did,
                    "handle" => @follower_handle,
                    "displayName" => "Follower"
                  }
                ]
              })

            :empty ->
              json(%{"followers" => []})
          end

        "#{@appview}/xrpc/com.atproto.identity.resolveHandle" ->
          assert {"handle", @follower_handle} in env.query
          json(%{"did" => @follower_did})

        @plc_url ->
          json(%{
            "id" => @follower_did,
            "alsoKnownAs" => ["at://#{@follower_handle}"],
            "service" => []
          })

        _url ->
          %Tesla.Env{status: 404, body: Jason.encode!(%{"error" => "NotFound"})}
      end
    end)

    %{target: target, link: link, mode: mode}
  end

  test "imports and safely removes an owned Bluesky follower", %{
    target: target,
    link: link,
    mode: mode
  } do
    assert :ok =
             ATProtoFollowerSyncWorker.perform(%Oban.Job{args: %{"link_id" => link.id}})

    identity = Identities.get_by_did(@follower_did)

    assert %FollowingRelationship{state: :follow_accept} =
             FollowingRelationship.get(identity.user, target)

    assert %Subscription{owns_relationship: true} =
             Repo.get_by(Subscription,
               target_user_id: target.id,
               follower_did: @follower_did
             )

    assert %Notification{type: "follow", user_id: target_id, activity: activity} =
             Notification.for_user(target) |> List.first()

    assert target_id == target.id
    assert activity.local == false
    assert activity.federated == false
    assert activity.data["unfathomably:bridgeProtocol"] == "atproto"

    assert :ok =
             ATProtoFollowerSyncWorker.perform(%Oban.Job{args: %{"link_id" => link.id}})

    assert Repo.aggregate(Notification, :count, :id) == 1

    query =
      from(activity in Activity,
        where: fragment("?->>'unfathomably:bridgeProtocol' = 'atproto'", activity.data)
      )

    assert Repo.aggregate(query, :count, :id) == 1

    Agent.update(mode, fn _mode -> :empty end)

    assert :ok =
             ATProtoFollowerSyncWorker.perform(%Oban.Job{args: %{"link_id" => link.id}})

    refute FollowingRelationship.get(identity.user, target)

    refute Repo.get_by(Subscription,
             target_user_id: target.id,
             follower_did: @follower_did
           )
  end
end

# end of test/pleroma/workers/atproto_follower_sync_worker_test.exs
