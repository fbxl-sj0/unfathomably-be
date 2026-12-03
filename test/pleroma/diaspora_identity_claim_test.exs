# Project: Unfathomably diaspora identity allocation
# File: diaspora_identity_claim_test.exs
# Purpose: Preserve ownership and atomicity when mirror allocation collides.
# Responsibilities: User uniqueness errors, mapping reuse and rollback boundaries.
# Does not discover public pods or send federation envelopes.

defmodule Pleroma.DiasporaIdentityClaimTest do
  use Pleroma.DataCase, async: false

  import Ecto.Query
  import Pleroma.Factory

  alias Pleroma.Diaspora.Entity
  alias Pleroma.Diaspora.Identities
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.Endpoint

  for collision <- [:actor, :nickname] do
    test "#{collision} collision is a normal failure and does not adopt the account" do
      profile = profile(unquote(collision))
      nickname = nickname(profile.guid)

      actor =
        if unquote(collision) == :actor,
          do: Endpoint.url() <> "/users/" <> nickname,
          else: Endpoint.url() <> "/users/existing-account"

      victim_nickname = if unquote(collision) == :actor, do: "occupied_actor", else: nickname
      victim = insert(:user, nickname: victim_nickname, ap_id: actor, is_admin: true)

      result = Identities.upsert(profile)
      assert match?({:error, _}, result)
      refute Repo.exists?(from(entity in Entity, where: entity.user_id == ^victim.id))
      assert User.get_by_id(victim.id).is_admin
      assert User.get_by_id(victim.id).ap_id == actor
    end
  end

  test "new allocation and repeated discovery keep one authoritative mapping" do
    profile = profile(:new)
    assert {:ok, user} = Identities.upsert(profile)
    assert {:ok, again} = Identities.upsert(profile)
    assert again.id == user.id
    assert Identities.get_by_guid(profile.guid).user_id == user.id

    assert Repo.aggregate(from(entity in Entity, where: entity.guid == ^profile.guid), :count) ==
             1
  end

  test "outer rollback removes both allocated rows and their cache entry" do
    profile = profile(:rollback)
    actor = Endpoint.url() <> "/users/" <> nickname(profile.guid)

    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               assert {:ok, _} = Identities.upsert(profile)
               Repo.rollback(:fixture_rollback)
             end)

    assert Identities.get_by_guid(profile.guid) == nil
    refute Repo.exists?(from(user in User, where: user.ap_id == ^actor))
    assert User.get_cached_by_ap_id(actor) == nil
  end

  test "mapping validation failure does not leave a user behind" do
    profile = profile(:invalid) |> Map.put(:public_key, nil)
    actor = Endpoint.url() <> "/users/" <> nickname(profile.guid)
    assert {:error, _} = Identities.upsert(profile)
    refute Repo.exists?(from(user in User, where: user.ap_id == ^actor))
    assert Identities.get_by_guid(profile.guid) == nil
  end

  for {label, claimed_id} <- [
        cross_pod: "claim@other.example",
        same_pod: "claim@diaspora.example"
      ] do
    test "#{label} discovery cannot adopt a GUID owned by another handle" do
      original = profile(unquote(label))
      assert {:ok, user} = Identities.upsert(original)
      existing = Identities.get_by_guid(original.guid)

      claimed = %{
        original
        | diaspora_id: unquote(claimed_id),
          public_key: "Untrusted replacement key",
          name: "Untrusted replacement profile"
      }

      assert {:error, _} = Identities.upsert(claimed)
      assert Identities.get_by_guid(original.guid).diaspora_id == original.diaspora_id
      assert Identities.get_by_guid(original.guid).public_key == existing.public_key
      assert User.get_by_id(user.id).name == user.name
      assert Identities.get_by_diaspora_id(claimed.diaspora_id) == nil
    end
  end

  test "discovery cannot replace the GUID behind an existing handle" do
    original = profile(:guid_change)
    assert {:ok, user} = Identities.upsert(original)
    claimed = %{original | guid: "private-replacement-identity-fixture"}

    assert {:error, _} = Identities.upsert(claimed)
    assert Identities.get_by_diaspora_id(original.diaspora_id).guid == original.guid
    assert Identities.get_by_guid(original.guid).user_id == user.id
  end

  test "stable identity discovery can rotate its key without changing ownership" do
    original = profile(:rotation)
    assert {:ok, user} = Identities.upsert(original)
    refreshed = %{original | public_key: "Rotated public key", name: "Refreshed profile"}

    assert {:ok, updated} = Identities.upsert(refreshed)
    assert updated.id == user.id
    assert updated.name == refreshed.name
    assert Identities.get_by_guid(original.guid).public_key == refreshed.public_key
  end

  test "hCard refresh retains fields supplied by a signed profile entity" do
    original = profile(:profile_fields)
    assert {:ok, user} = Identities.upsert(original)

    assert :ok =
             Identities.apply_entity_profile(%{
               "author" => original.diaspora_id,
               "public" => true,
               "bio" => "Public profile biography",
               "location" => "Private fixture location",
               "searchable" => false
             })

    before = User.get_by_id(user.id)
    assert {:ok, updated} = Identities.upsert(original)
    assert updated.raw_bio == before.raw_bio
    assert updated.bio == before.bio

    assert updated.actor_extensions["diaspora"]["profile"] ==
             before.actor_extensions["diaspora"]["profile"]

    assert Identities.get_by_guid(original.guid).metadata["location"] ==
             "Private fixture location"

    refute updated.is_discoverable
  end

  defp profile(label) do
    %{
      diaspora_id: "#{label}@diaspora.example",
      guid: "private-diaspora-#{label}-fixture",
      pod_url: "https://diaspora.example",
      profile_url: "https://diaspora.example/u/#{label}",
      receive_url: "https://diaspora.example/receive/users/#{label}",
      public_key: "Private identity allocation fixture",
      name: "Private fixture",
      nickname: to_string(label),
      avatar_url: nil
    }
  end

  defp nickname(guid) do
    "diaspora_" <>
      (:crypto.hash(:sha256, guid) |> Base.encode16(case: :lower) |> String.slice(0, 24))
  end
end

# end of diaspora_identity_claim_test.exs
