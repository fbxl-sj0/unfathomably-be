# Unfathomably Nostr bridge tests
#
# File: identity_claims_test.exs
# Purpose: Guard unverified NIP-39 claim parsing and signed profile import.
# Responsibilities: Test safe proof links, bounded inputs and replacement.
# This file intentionally does not fetch public proofs or contact live relays.

defmodule Pleroma.Nostr.IdentityClaimsTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Nostr
  alias Pleroma.Nostr.Bridge
  alias Pleroma.Nostr.Entity
  alias Pleroma.Nostr.IdentityClaims
  alias Pleroma.Nostr.Protocol
  alias Pleroma.Notification
  alias Pleroma.Repo
  alias Pleroma.User

  @relay "wss://nostr.example"
  @private_key String.duplicate("0", 63) <> "1"

  setup do
    clear_config([Nostr],
      enabled: true,
      bridge_secret: String.duplicate("bridge-secret-", 3),
      relay_url: "wss://local.example/relay",
      external_relays: [@relay],
      discovery_relays: [],
      allow_user_relays: true
    )
  end

  test "recognizes Bluesky and Discord and ignores extension parameters" do
    assert [
             %{"platform" => "bluesky", "identity" => "alice.example", "proof" => "3lproof"},
             %{"platform" => "discord", "identity" => "alice", "proof" => "123/456/789"}
           ] =
             IdentityClaims.parse(%{
               "tags" => [
                 ["i", "bluesky:Alice.Example", "3lproof", "future extension"],
                 ["i", "discord:alice", "123/456/789"]
               ]
             })
  end

  test "normalizes case-insensitive identities before duplicate removal" do
    assert [%{"identity" => "alice", "proof" => "abcd"}] =
             IdentityClaims.parse(%{
               "tags" => [["i", "github:Alice", "abcd"], ["i", "github:alice", "ef01"]]
             })
  end

  test "limits presentation without truncating identities or proofs" do
    tags = Enum.map(1..20, &["i", "github:reader#{&1}", "abcd"])
    assert length(IdentityClaims.parse(%{"tags" => tags})) == 16

    assert [] =
             IdentityClaims.parse(%{
               "tags" => [
                 ["i", "github:" <> String.duplicate("a", 256), "abcd"],
                 ["i", "github:alice", String.duplicate("a", 513)]
               ]
             })
  end

  test "rejects malformed tags and control characters" do
    assert [] = IdentityClaims.parse(%{"tags" => nil})
    assert [] = IdentityClaims.parse(nil)

    assert [] =
             IdentityClaims.parse(%{
               "tags" => [
                 ["i", "github:alice\t", "abcd"],
                 ["i", "github:alice", "ab\r\ncd"],
                 ["i", "unknown:alice", "proof"],
                 ["i", "github:alice", %{"url" => "https://example.com"}],
                 ["i", "github:alice"],
                 nil
               ]
             })
  end

  test "constructs the six providers' proof URLs" do
    examples = [
      {"github", "alice", "abcd", "https://gist.github.com/alice/abcd"},
      {"twitter", "alice", "123", "https://twitter.com/alice/status/123"},
      {"mastodon", "social.example/@alice", "B9post", "https://social.example/@alice/B9post"},
      {"telegram", "123", "publicgroup/456", "https://t.me/publicgroup/456"},
      {"bluesky", "alice.example", "3lproof",
       "https://bsky.app/profile/alice.example/post/3lproof"},
      {"discord", "alice", "123/456/789", "https://discord.com/channels/123/456/789"}
    ]

    for {provider, identity, proof, expected} <- examples do
      assert expected == IdentityClaims.proof_url(claim(provider, identity, proof))
    end
  end

  test "encodes a legal record key as one path segment" do
    assert "https://bsky.app/profile/alice.example/post/proof%3Akey" ==
             IdentityClaims.proof_url(claim("bluesky", "alice.example", "proof:key"))
  end

  test "never constructs links from alternate authority or path syntax" do
    examples = [
      {"mastodon", "alice@evil.example/@alice", "123"},
      {"mastodon", "social.example/@alice?redirect=evil", "123"},
      {"mastodon", "social.example/@alice#fragment", "123"},
      {"mastodon", "social.example:70000/@alice", "123"},
      {"mastodon", "social.example/@alice", ".."},
      {"github", "alice/other", "abcd"},
      {"github", "alice", "../other"},
      {"bluesky", "alice.example/other", "proof"},
      {"bluesky", "alice..example", "proof"},
      {"bluesky", "alice.example", "../other"},
      {"discord", "alice", "123/456/789?redirect=evil"},
      {"telegram", "123", "publicgroup/456#fragment"}
    ]

    for {provider, identity, proof} <- examples do
      assert is_nil(IdentityClaims.proof_url(claim(provider, identity, proof)))
    end
  end

  test "signed kind10011 imports proof links without activities or notifications" do
    {:ok, event} =
      Protocol.sign_event(
        10_011,
        [["i", "bluesky:Alice.Example", "3lproof"], ["i", "discord:alice", "123/456/789"]],
        "",
        @private_key
      )

    user = insert_profile(event["pubkey"])
    activities = Repo.aggregate(Activity, :count)
    notifications = Repo.aggregate(Notification, :count)

    assert {:ok, ^event} = Bridge.ingest_event(event, @relay, :relay)
    updated = Repo.get!(User, user.id)

    assert Enum.any?(
             updated.fields,
             &String.contains?(&1["value"], "https://bsky.app/profile/alice.example/post/3lproof")
           )

    assert Enum.any?(
             updated.fields,
             &String.contains?(&1["value"], "https://discord.com/channels/123/456/789")
           )

    assert Enum.all?(updated.fields, &is_nil(&1["verified_at"]))
    assert length(updated.actor_extensions["nostr"]["external_identities"]) == 2
    assert Repo.aggregate(Activity, :count) == activities
    assert Repo.aggregate(Notification, :count) == notifications
  end

  test "a newer signed empty claim list removes previously presented links" do
    {:ok, event} =
      Protocol.sign_event(10_011, [["i", "bluesky:alice.example", "3lproof"]], "", @private_key)

    user = insert_profile(event["pubkey"])
    assert {:ok, ^event} = Bridge.ingest_event(event, @relay, :relay)

    {:ok, replacement} =
      Protocol.sign_event(10_011, [], "", @private_key, created_at: event["created_at"] + 1)

    assert {:ok, ^replacement} = Bridge.ingest_event(replacement, @relay, :relay)
    assert Repo.get!(User, user.id).fields == []
  end

  test "unsafe cached claims remain escaped text rather than active links" do
    {:ok, event} =
      Protocol.sign_event(10_011, [["i", "github:alice<svg>", "abcd"]], "", @private_key)

    user = insert_profile(event["pubkey"])
    assert {:ok, ^event} = Bridge.ingest_event(event, @relay, :relay)

    assert [%{"value" => "alice&lt;svg&gt;", "verified_at" => nil}] =
             Repo.get!(User, user.id).fields
  end

  defp claim(provider, identity, proof),
    do: %{"platform" => provider, "identity" => identity, "proof" => proof}

  defp insert_profile(pubkey) do
    user = insert(:user, local: false)

    %Entity{}
    |> Entity.changeset(%{
      user_id: user.id,
      kind: "mirror_profile",
      pubkey: pubkey,
      relay_url: @relay
    })
    |> Repo.insert!()

    user
  end
end

# end of identity_claims_test.exs
