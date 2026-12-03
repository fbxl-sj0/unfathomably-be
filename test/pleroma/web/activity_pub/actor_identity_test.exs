# Unfathomably: Canonical ActivityPub actor identity tests
#
# File: actor_identity_test.exs
#
# Purpose:
#   Keep actor IDs and verified WebFinger handles tied to their owners.
#   Tests use a private database and fixture actor documents.

defmodule Pleroma.Web.ActivityPub.ActorIdentityTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Object.Fetcher
  alias Pleroma.RepositoryQueryProbe
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Workers.UserRefreshWorker

  import Mock
  import Pleroma.Factory

  test "an inferred handle cannot displace an existing canonical actor" do
    old_user =
      insert(:user,
        local: false,
        nickname: "alice@example.com",
        ap_id: "https://example.com/actors/old-alice"
      )

    assert {:ok, resolved} =
             ActivityPub.maybe_handle_clashing_nickname(%{
               nickname: old_user.nickname,
               nickname_authoritative: false,
               ap_id: "https://example.com/actors/new-alice"
             })

    assert User.get_by_id(old_user.id).nickname == "alice@example.com"
    assert resolved.nickname != old_user.nickname
    assert String.ends_with?(resolved.nickname, "@example.com")
  end

  test "a verified WebFinger handle can release the previous remote nickname" do
    old_user =
      insert(:user,
        local: false,
        nickname: "alice@example.com",
        ap_id: "https://example.com/actors/old-alice"
      )

    assert {:ok, resolved} =
             ActivityPub.maybe_handle_clashing_nickname(%{
               nickname: old_user.nickname,
               nickname_authoritative: true,
               ap_id: "https://example.com/actors/new-alice"
             })

    assert resolved.nickname == "alice@example.com"
    assert User.get_by_id(old_user.id).nickname != "alice@example.com"
  end

  test "a refresh cannot reassign an actor ID already owned by a separate profile" do
    clear_config([:instance, :federating], true)
    {original, owner} = conflicting_profiles()
    document = actor_document(owner.ap_id)
    original_id = original.ap_id
    job = %Oban.Job{args: %{"op" => "refresh", "ap_id" => original_id}}

    {results, queries} =
      RepositoryQueryProbe.capture(fn ->
        with_mock Fetcher, [:passthrough],
          fetch_remote_actor_document: fn ^original_id -> {:ok, document} end do
          {
            ActivityPub.make_user_from_ap_id(original_id, nickname_from_acct: original.nickname),
            UserRefreshWorker.perform(job)
          }
        end
      end)

    assert {{:error, :actor_id_conflict}, {:cancel, :actor_id_conflict}} = results
    refute Enum.any?(queries, &String.starts_with?(&1.query, ~s(UPDATE "users")))

    assert_profile_unchanged(original)
    assert_profile_unchanged(owner)
  end

  test "the unique index rolls back the refresh if the destination is claimed after the lookup" do
    clear_config([:instance, :federating], true)
    {original, owner} = conflicting_profiles()
    original_id = original.ap_id
    canonical_id = owner.ap_id
    document = actor_document(canonical_id)

    # Hide the owner from the preflight lookup only. The writes still reach
    # PostgreSQL, where another writer's claim would already be visible.
    with_mocks [
      {Fetcher, [:passthrough],
       [fetch_remote_actor_document: fn ^original_id -> {:ok, document} end]},
      {User, [:passthrough],
       [
         get_by_ap_id: fn
           ^canonical_id -> nil
           other -> :meck.passthrough([other])
         end
       ]}
    ] do
      assert {:error, :actor_id_conflict} =
               ActivityPub.make_user_from_ap_id(original_id,
                 nickname_from_acct: original.nickname
               )
    end

    assert_profile_unchanged(original)
    assert_profile_unchanged(owner)
  end

  defp conflicting_profiles do
    original =
      insert(:user,
        local: false,
        nickname: "alice@remote.example",
        ap_id: "https://remote.example/users/old"
      )

    owner =
      insert(:user,
        local: false,
        nickname: "canonical@remote.example",
        ap_id: "https://remote.example/actors/alice"
      )

    {original, owner}
  end

  defp assert_profile_unchanged(profile) do
    fields = [:ap_id, :nickname, :name, :last_refreshed_at]
    assert Map.take(User.get_by_id(profile.id), fields) == Map.take(profile, fields)
  end

  test "a refresh still applies a canonical actor ID that has no other owner" do
    clear_config([:instance, :federating], true)

    original =
      insert(:user,
        local: false,
        nickname: "alice@remote.example",
        ap_id: "https://remote.example/users/old"
      )

    original_id = original.ap_id
    canonical_id = "https://remote.example/actors/alice"
    document = actor_document(canonical_id)

    with_mock Fetcher, [:passthrough],
      fetch_remote_actor_document: fn ^original_id -> {:ok, document} end do
      assert {:ok, %User{ap_id: ^canonical_id} = updated} =
               ActivityPub.make_user_from_ap_id(original_id)

      assert updated.id == original.id
    end

    assert User.get_by_ap_id(canonical_id).id == original.id
  end

  defp actor_document(ap_id) do
    %{
      "id" => ap_id,
      "type" => "Person",
      "preferredUsername" => "alice",
      "name" => "Alice",
      "inbox" => ap_id <> "/inbox",
      "outbox" => ap_id <> "/outbox"
    }
  end
end

# end of actor_identity_test.exs
