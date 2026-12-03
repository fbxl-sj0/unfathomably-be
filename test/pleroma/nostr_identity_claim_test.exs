# Project: Unfathomably protocol identity ownership
# File: nostr_identity_claim_test.exs
# Purpose: Refuse unrelated local accounts when claiming a Nostr mirror identity.
# Responsibilities: Actor/nickname collisions and authoritative mapping reuse.
# Does not fetch external relay events or create production accounts.

defmodule Pleroma.NostrIdentityClaimTest do
  use Pleroma.DataCase, async: false

  import Ecto.Query
  import Pleroma.Factory

  alias Pleroma.Nostr.Entity
  alias Pleroma.Nostr.Identity
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.Endpoint

  test "an unrelated account at the generated actor URI is not adopted" do
    pubkey = String.duplicate("a", 64)
    nickname = "nostr_" <> String.slice(pubkey, 0, 24)

    victim =
      insert(:user,
        nickname: nickname,
        ap_id: Endpoint.url() <> "/users/" <> nickname,
        is_admin: true,
        actor_extensions: %{}
      )

    result = Identity.resolve(%{type: :profile, pubkey: pubkey, relays: []})
    refute Repo.exists?(from(entity in Entity, where: entity.user_id == ^victim.id))
    assert match?({:error, _}, result)
    assert User.get_by_id(victim.id).actor_extensions == %{}
    assert User.get_by_id(victim.id).is_admin
  end

  test "a conflicting nickname returns an ordinary error without creating a mapping" do
    pubkey = String.duplicate("b", 64)
    nickname = "nostr_" <> String.slice(pubkey, 0, 24)
    victim = insert(:user, nickname: nickname, ap_id: Endpoint.url() <> "/users/original-account")

    result = Identity.resolve(%{type: :profile, pubkey: pubkey, relays: []})
    assert match?({:error, _}, result)
    refute Repo.exists?(from(entity in Entity, where: entity.user_id == ^victim.id))
    assert User.get_by_id(victim.id).ap_id == victim.ap_id
  end

  test "an existing authoritative mapping is reused independently of nickname" do
    pubkey = String.duplicate("c", 64)
    user = insert(:user, nickname: "owned_mirror")

    entity =
      %Entity{}
      |> Entity.changeset(%{user_id: user.id, kind: "mirror_profile", pubkey: pubkey})
      |> Repo.insert!()

    assert {:ok, resolved} = Identity.resolve(%{type: :profile, pubkey: pubkey, relays: []})
    assert resolved.id == user.id
    assert Identity.get_profile(pubkey).id == entity.id
  end

  test "a new mirror commits the user and its mapping together" do
    pubkey = String.duplicate("d", 64)
    assert {:ok, user} = Identity.resolve(%{type: :profile, pubkey: pubkey, relays: []})
    assert Identity.get_profile(pubkey).user_id == user.id
    assert user.actor_extensions["nostr"]["pubkey"] == pubkey
    assert user.actor_extensions["nostr"]["mirror"] == true
    assert {:ok, again} = Identity.resolve(%{type: :profile, pubkey: pubkey, relays: []})
    assert again.id == user.id
  end

  test "an outer rollback leaves neither a mirror user nor its mapping" do
    pubkey = String.duplicate("e", 64)
    ap_id = Endpoint.url() <> "/users/nostr_" <> String.slice(pubkey, 0, 24)

    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               assert {:ok, _} = Identity.resolve(%{type: :profile, pubkey: pubkey, relays: []})
               Repo.rollback(:fixture_rollback)
             end)

    refute Repo.exists?(from(user in User, where: user.ap_id == ^ap_id))
    assert Identity.get_profile(pubkey) == nil
    assert User.get_cached_by_ap_id(ap_id) == nil
  end
end

# end of nostr_identity_claim_test.exs
