# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: forwarded_activity_verifier_test.exs
# Purpose: exercise public inbox-forwarding origin authentication.
# Responsibilities: cover canonical activity, audience, and proof-marker guards.
# This file does not perform live federation or cryptographic proof verification.

defmodule Pleroma.Web.ActivityPub.ForwardedActivityVerifierTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.ActivityPub.ForwardedActivityVerifier

  @actor "https://origin.example/users/alice"
  @activity_id "https://origin.example/users/alice/statuses/1/activity"
  @object_id "https://origin.example/users/alice/statuses/1"
  @forwarder "https://forwarder.example/users/bob"
  @public "https://www.w3.org/ns/activitystreams#Public"

  test "returns the canonical origin document for a public forwarded Create" do
    forwarded = forwarded_activity()
    canonical = canonical_activity()
    fetcher = fn @activity_id -> {:ok, canonical} end

    assert {:ok, ^canonical} =
             ForwardedActivityVerifier.verify_and_fetch(forwarded, @forwarder, fetcher)
  end

  test "does not retain content, audience, contexts or extra fields from a forwarded payload" do
    canonical = canonical_activity()

    forwarded =
      forwarded_activity()
      |> Map.put("to", ["https://untrusted.example/users/target"])
      |> Map.put("audience", "https://untrusted.example/groups/target")
      |> Map.put("@context", [
        "https://www.w3.org/ns/activitystreams",
        "https://untrusted.example/context"
      ])
      |> Map.put("forwarderOnly", true)
      |> put_in(["object", "content"], "Untrusted forwarded content")
      |> put_in(["object", "@context"], [
        "https://www.w3.org/ns/activitystreams",
        "https://untrusted.example/object-context"
      ])
      |> put_in(["object", "attachment"], [
        %{"type" => "Document", "url" => "https://untrusted.example/file"}
      ])

    assert {:ok, ^canonical} =
             ForwardedActivityVerifier.verify_and_fetch(forwarded, @forwarder, fn @activity_id ->
               {:ok, canonical}
             end)
  end

  test "Public addressing does not override a canonical direct-message marker" do
    for canonical <- [
          Map.put(canonical_activity(), "directMessage", true),
          put_in(canonical_activity(), ["object", "directMessage"], true)
        ] do
      refute ForwardedActivityVerifier.forwardable?(
               Map.put(canonical, "signature", legacy_signature())
             )

      assert {:error, :non_public_activity} =
               ForwardedActivityVerifier.verify_and_fetch(
                 forwarded_activity(),
                 @forwarder,
                 fn @activity_id -> {:ok, canonical} end
               )
    end
  end

  test "a fragment Update cannot publish a canonical direct-message object" do
    object = Map.put(canonical_activity()["object"], "directMessage", true)

    assert {:error, :non_public_activity} =
             ForwardedActivityVerifier.verify_and_fetch(fragment_update(), @forwarder, fn _ ->
               {:ok, object}
             end)
  end

  test "does not authorize a private activity" do
    canonical =
      canonical_activity()
      |> put_in(["cc"], [@forwarder])
      |> put_in(["object", "cc"], [@forwarder])

    fetcher = fn @activity_id -> {:ok, canonical} end

    assert {:error, :non_public_activity} =
             ForwardedActivityVerifier.verify_and_fetch(
               forwarded_activity(),
               @forwarder,
               fetcher
             )
  end

  test "accepts a canonical public activity when its forwarder is not explicitly addressed" do
    canonical =
      canonical_activity()
      |> put_in(["cc"], [@public])
      |> put_in(["object", "cc"], [@public])

    fetcher = fn @activity_id -> {:ok, canonical} end

    assert {:ok, ^canonical} =
             ForwardedActivityVerifier.verify_and_fetch(
               forwarded_activity(),
               @forwarder,
               fetcher
             )
  end

  test "returns a canonical public actor Update" do
    actor_update = %{
      "id" => @actor <> "#updates/1",
      "type" => "Update",
      "actor" => @actor,
      "to" => [@public],
      "object" => %{"id" => @actor, "type" => "Person", "name" => "Alice"}
    }

    forwarded = Map.put(actor_update, "signature", legacy_signature())
    fetcher = fn _activity_id -> {:ok, actor_update} end

    assert {:ok, ^actor_update} =
             ForwardedActivityVerifier.verify_and_fetch(forwarded, @forwarder, fetcher)
  end

  test "returns a canonical public Delete without trusting the embedded proof alone" do
    delete = %{
      "id" => @activity_id <> "#delete",
      "type" => "Delete",
      "actor" => @actor,
      "to" => [@public],
      "object" => %{"id" => @object_id, "type" => "Tombstone"}
    }

    forwarded = Map.put(delete, "signature", legacy_signature())
    fetcher = fn _activity_id -> {:ok, delete} end

    assert {:ok, ^delete} =
             ForwardedActivityVerifier.verify_and_fetch(forwarded, @forwarder, fetcher)
  end

  test "accepts a public forwarded Announce of an object on another host" do
    canonical = reaction_activity("Announce")
    forwarded = Map.put(canonical, "signature", legacy_signature())

    assert {:ok, ^canonical} =
             ForwardedActivityVerifier.verify_and_fetch(forwarded, @forwarder, fn _ ->
               {:ok, canonical}
             end)
  end

  test "authenticates a public forwarded Like without a legacy proof at its origin" do
    like = reaction_activity("Like")

    assert ForwardedActivityVerifier.forwardable?(like)

    assert {:ok, ^like} =
             ForwardedActivityVerifier.verify_and_fetch(like, @forwarder, fn _ ->
               {:ok, like}
             end)
  end

  test "does not apply an old Like after its origin serves an Undo instead" do
    like = reaction_activity("Like")
    undo = %{like | "id" => like["id"] <> "#undo", "type" => "Undo", "object" => like["id"]}

    assert {:error, :origin_mismatch} =
             ForwardedActivityVerifier.verify_and_fetch(like, @forwarder, fn _ ->
               {:ok, undo}
             end)
  end

  test "does not trust a public forwarded Like when the canonical Like is private" do
    like = reaction_activity("Like")
    private = Map.put(like, "to", [@forwarder])

    assert {:error, :non_public_activity} =
             ForwardedActivityVerifier.verify_and_fetch(like, @forwarder, fn _ ->
               {:ok, private}
             end)
  end

  test "does not ignore a malformed embedded proof on a forwarded reaction" do
    like = reaction_activity("Like")
    proof = Map.put(legacy_signature(), "creator", @forwarder <> "#main-key")
    forwarded = Map.put(like, "signature", proof)

    assert {:error, :invalid_legacy_signature} =
             ForwardedActivityVerifier.verify_and_fetch(forwarded, @forwarder, fn _ ->
               flunk("the origin must not be fetched for a bad supplied proof")
             end)
  end

  test "rejects a relay body that names a different canonical object" do
    forwarded = put_in(forwarded_activity()["object"]["id"], @object_id <> "-other")
    fetcher = fn @activity_id -> {:ok, canonical_activity()} end

    assert {:error, :origin_mismatch} =
             ForwardedActivityVerifier.verify_and_fetch(forwarded, @forwarder, fetcher)
  end

  test "rejects unsupported destructive activity types" do
    forwarded = Map.put(forwarded_activity(), "type", "Block")

    assert {:error, :invalid_forwarded_activity} =
             ForwardedActivityVerifier.verify_and_fetch(forwarded, @forwarder, fn _ ->
               flunk("the origin must not be fetched for a rejected activity type")
             end)
  end

  test "rejects a legacy signature whose creator is not the payload actor" do
    forwarded =
      put_in(forwarded_activity()["signature"]["creator"], @forwarder <> "#main-key")

    assert {:error, :invalid_legacy_signature} =
             ForwardedActivityVerifier.verify_and_fetch(forwarded, @forwarder, fn _ ->
               flunk("the origin must not be fetched for an invalid signature envelope")
             end)
  end

  test "rejects a legacy signature with a conflicting verification method" do
    forwarded =
      put_in(
        forwarded_activity()["signature"]["verificationMethod"],
        @forwarder <> "#main-key"
      )

    assert {:error, :invalid_legacy_signature} =
             ForwardedActivityVerifier.verify_and_fetch(forwarded, @forwarder, fn _ ->
               flunk("the origin must not be fetched for an ambiguous signature envelope")
             end)
  end

  test "rejects an oversized legacy signature before decoding or fetching" do
    forwarded =
      put_in(
        forwarded_activity()["signature"]["signatureValue"],
        String.duplicate("A", 10_000)
      )

    refute ForwardedActivityVerifier.forwardable?(forwarded)

    assert {:error, :invalid_legacy_signature} =
             ForwardedActivityVerifier.verify_and_fetch(forwarded, @forwarder, fn _ ->
               flunk("an oversized signature must not trigger an origin fetch")
             end)
  end

  test "accepts a matching creator and verification method" do
    forwarded =
      put_in(
        forwarded_activity()["signature"]["verificationMethod"],
        @actor <> "#main-key"
      )

    canonical = canonical_activity()

    assert {:ok, ^canonical} =
             ForwardedActivityVerifier.verify_and_fetch(forwarded, @forwarder, fn @activity_id ->
               {:ok, canonical}
             end)
  end

  test "accepts Hubzilla's bare actor URL creator only after fetching the origin" do
    forwarded = put_in(forwarded_activity()["signature"]["creator"], @actor)
    canonical = canonical_activity()

    assert {:ok, ^canonical} =
             ForwardedActivityVerifier.verify_and_fetch(forwarded, @forwarder, fn @activity_id ->
               {:ok, canonical}
             end)
  end

  test "an actor URL marker does not bypass canonical author checks" do
    forwarded = put_in(forwarded_activity()["signature"]["creator"], @actor)
    canonical = put_in(canonical_activity()["object"]["attributedTo"], @forwarder)

    assert {:error, :origin_mismatch} =
             ForwardedActivityVerifier.verify_and_fetch(forwarded, @forwarder, fn _ ->
               {:ok, canonical}
             end)
  end

  test "reconstructs a fragment Update using only canonical object data" do
    forwarded = fragment_update()
    canonical = canonical_activity()["object"]
    activity_id = forwarded["id"]

    assert {:ok, verified} =
             ForwardedActivityVerifier.verify_and_fetch(forwarded, @forwarder, fn ^activity_id ->
               {:ok, canonical}
             end)

    assert verified["id"] == activity_id
    assert verified["type"] == "Update"
    assert verified["actor"] == @actor
    assert verified["object"] == canonical
    assert verified["to"] == canonical["to"]
    refute Map.has_key?(verified, "signature")
  end

  test "fragment Update rejects a different author, object or non-editable type" do
    object = canonical_activity()["object"]

    for canonical <- [
          Map.put(object, "attributedTo", @forwarder),
          Map.put(object, "id", @object_id <> "-other"),
          Map.put(object, "type", "Tombstone")
        ] do
      assert {:error, :origin_mismatch} =
               ForwardedActivityVerifier.verify_and_fetch(fragment_update(), @forwarder, fn _ ->
                 {:ok, canonical}
               end)
    end
  end

  test "does not reconstruct Updates without an exact object URL fragment anchor" do
    for id <- [@object_id, @activity_id <> "#updates/1"] do
      forwarded = Map.put(fragment_update(), "id", id)

      assert {:error, :origin_mismatch} =
               ForwardedActivityVerifier.verify_and_fetch(forwarded, @forwarder, fn _ ->
                 {:ok, canonical_activity()["object"]}
               end)
    end
  end

  test "public forwarded addressing cannot authorize a private canonical Update" do
    object = Map.put(canonical_activity()["object"], "cc", [@forwarder])

    assert {:error, :non_public_activity} =
             ForwardedActivityVerifier.verify_and_fetch(fragment_update(), @forwarder, fn _ ->
               {:ok, object}
             end)
  end

  test "a Public tag is not a public delivery audience" do
    private =
      canonical_activity()
      |> put_in(["cc"], [@forwarder])
      |> put_in(["object", "cc"], [@forwarder])
      |> put_in(["object", "tag"], [%{"href" => @public}])
      |> Map.put("tag", [%{"id" => @public}])

    refute ForwardedActivityVerifier.forwardable?(
             Map.put(private, "signature", legacy_signature())
           )

    assert {:error, :non_public_activity} =
             ForwardedActivityVerifier.verify_and_fetch(forwarded_activity(), @forwarder, fn _ ->
               {:ok, private}
             end)
  end

  defp fragment_update do
    forwarded_activity()
    |> Map.put("type", "Update")
    |> Map.put("id", @object_id <> "#updates/1")
    |> Map.put("to", ["https://untrusted.example/users/target"])
    |> put_in(["object", "content"], "Untrusted forwarded content")
  end

  defp reaction_activity(type) do
    %{
      "id" => @actor <> "/activities/" <> String.downcase(type) <> "/1",
      "type" => type,
      "actor" => @actor,
      "to" => [@public],
      "object" => "https://other.example/objects/1"
    }
  end

  defp forwarded_activity do
    canonical_activity()
    |> Map.put("signature", legacy_signature())
  end

  defp legacy_signature do
    %{
      "type" => "RsaSignature2017",
      "creator" => @actor <> "#main-key",
      "created" => DateTime.utc_now() |> DateTime.add(-60, :second) |> DateTime.to_iso8601(),
      "signatureValue" => Base.encode64(:crypto.strong_rand_bytes(256))
    }
  end

  defp canonical_activity do
    %{
      "id" => @activity_id,
      "type" => "Create",
      "actor" => @actor,
      "to" => [@actor <> "/followers"],
      "cc" => [@public, @forwarder],
      "object" => %{
        "id" => @object_id,
        "type" => "Note",
        "attributedTo" => @actor,
        "to" => [@actor <> "/followers"],
        "cc" => [@public, @forwarder],
        "content" => "Origin-authenticated content"
      }
    }
  end
end

# end of forwarded_activity_verifier_test.exs
