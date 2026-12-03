# Unfathomably BE
# ----------------
#
# File: test/pleroma/atproto/identity_concurrency_test.exs
#
# Purpose:
#   Verify collision-safe creation of Bluesky mirror accounts.
#
# Responsibilities:
#   - reproduce a stale lookup before a competing identity claim becomes visible
#   - preserve existing account ownership when a deterministic address collides
#   - retain ordinary profile updates and stable identity keys
#
# This file intentionally does NOT contact an AppView or provision PDS accounts.

defmodule Pleroma.ATProto.IdentityConcurrencyTest do
  use Pleroma.DataCase

  import Mock
  import Pleroma.Factory

  alias Ecto.Changeset
  alias Pleroma.ATProto.Client
  alias Pleroma.ATProto.Identities
  alias Pleroma.ATProto.Identity
  alias Pleroma.User
  alias Pleroma.Web.Endpoint

  @did "did:plc:cccccccccccccccccccccccc"

  test "creation rechecks the winner after an initially stale DID lookup" do
    with_mock Client, [], pds_url: fn @did -> {:error, :not_found} end do
      assert {:ok, winner} = Identities.upsert_profile(profile())
      Process.put(:identity_lookup_count, 0)

      with_mock Repo, [:passthrough], one: &stale_identity_lookup/1 do
        assert {:ok, reused} = Identities.upsert_profile(profile())
        assert reused.id == winner.id
        assert Process.get(:identity_lookup_count) == 3
      end

      assert Repo.aggregate(Identity, :count) == 1
      assert Repo.aggregate(User, :count) == 1
    end
  end

  test "an unrelated account at the mirror address is not adopted or overwritten" do
    fragment = :sha256 |> :crypto.hash(@did) |> Base.encode16(case: :lower) |> String.slice(0, 24)
    nickname = "atproto_" <> fragment

    owner =
      insert(:user,
        nickname: nickname,
        ap_id: Endpoint.url() <> "/users/" <> nickname,
        name: "Existing local account"
      )

    with_mock Client, [], pds_url: fn @did -> {:error, :not_found} end do
      assert {:error, :could_not_create_identity} = Identities.upsert_profile(profile())
    end

    assert Repo.get!(User, owner.id).name == "Existing local account"
    assert Repo.aggregate(Identity, :count) == 0
    assert Repo.aggregate(User, :count) == 1
  end

  test "ordinary refresh updates presentation without changing identity or keys" do
    with_mock Client, [], pds_url: fn @did -> {:error, :not_found} end do
      assert {:ok, first} = Identities.upsert_profile(profile())

      assert {:ok, updated} =
               Identities.upsert_profile(Map.put(profile(), "displayName", "Updated"))

      assert updated.id == first.id
      assert updated.keys == first.keys
      assert updated.name == "Updated"
      assert Repo.aggregate(Identity, :count) == 1
      assert Repo.aggregate(User, :count) == 1
    end
  end

  test "refresh preserves fields committed after its identity lookup" do
    with_mock Client, [], pds_url: fn @did -> {:error, :not_found} end do
      assert {:ok, first} = Identities.upsert_profile(profile())
      Process.put(:profile_lookup_count, 0)

      with_mock Repo, [:passthrough], one: &interleave_profile_fields/1 do
        assert {:ok, refreshed} =
                 Identities.upsert_profile(Map.put(profile(), "displayName", "Refreshed"))

        assert refreshed.id == first.id
        assert refreshed.name == "Refreshed"
        assert refreshed.actor_extensions["profile_fixture"] == "retained"
      end

      assert Identities.get_by_did(@did).metadata["profile_fixture"] == "retained"
      Process.delete(:profile_lookup_count)
    end
  end

  defp interleave_profile_fields(
         %Ecto.Query{from: %{source: {"atproto_identities", Identity}}} = query
       ) do
    result = :meck.passthrough([query])
    count = Process.get(:profile_lookup_count) + 1
    Process.put(:profile_lookup_count, count)

    # The first lookup checks the handle. Interleave after the write path's
    # actual lookup, returning its original snapshot while SQL now has new data.
    if count == 2 do
      result.user
      |> Changeset.change(
        actor_extensions:
          Map.put(result.user.actor_extensions || %{}, "profile_fixture", "retained")
      )
      |> Repo.update!()

      result
      |> Identity.changeset(%{
        metadata: Map.put(result.metadata || %{}, "profile_fixture", "retained")
      })
      |> Repo.update!()
    end

    result
  end

  defp interleave_profile_fields(query), do: :meck.passthrough([query])

  defp stale_identity_lookup(
         %Ecto.Query{from: %{source: {"atproto_identities", Identity}}} = query
       ) do
    count = Process.get(:identity_lookup_count) + 1
    Process.put(:identity_lookup_count, count)

    # The unlocked lookups miss the competing commit. The locked query sees it.
    if count <= 2, do: nil, else: :meck.passthrough([query])
  end

  defp stale_identity_lookup(query), do: :meck.passthrough([query])

  defp profile, do: %{"did" => @did, "displayName" => "Reader"}
end

# end of test/pleroma/atproto/identity_concurrency_test.exs
