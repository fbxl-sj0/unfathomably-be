# Pleroma: A lightweight social networking server
# Copyright (C) 2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: quote_revocation_uri_test.exs
# Purpose: Bind stamp-only Deletes to previously accepted quote grants.
# Responsibilities: Author checks, wire preservation and non-destructive revocation.
# This file does not verify HTTP signatures or forward remote activities.

defmodule Pleroma.QuoteRevocationUriTest do
  use Pleroma.DataCase

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.QuoteAuthorization
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.ObjectValidator
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Web.ActivityPub.SideEffects

  setup do
    author = insert(:user)
    quoter = insert(:user)

    target =
      insert(:note,
        data: %{"id" => author.ap_id <> "/target", "type" => "Note", "actor" => author.ap_id}
      )

    quote =
      insert(:note,
        data: %{
          "id" => quoter.ap_id <> "/quote",
          "type" => "Note",
          "actor" => quoter.ap_id,
          "quoteUrl" => target.data["id"],
          "quoteState" => "accepted"
        }
      )

    stamp = author.ap_id <> "/authorizations/1"

    record =
      Repo.insert!(
        QuoteAuthorization.changeset(%QuoteAuthorization{}, %{
          quote_object_id: quote.id,
          quoted_object_id: target.id,
          quote_actor: quoter.ap_id,
          quoted_actor: author.ap_id,
          authorization_ap_id: stamp,
          state: "accepted",
          policy: "manual",
          local: false
        })
      )

    delete = %{
      "id" => author.ap_id <> "/activities/delete-stamp",
      "type" => "Delete",
      "actor" => author.ap_id,
      "object" => stamp,
      "to" => [quoter.ap_id],
      "cc" => []
    }

    %{author: author, quote: quote, target: target, stamp: stamp, record: record, delete: delete}
  end

  test "URI validation preserves the wire object and revocation leaves both posts intact",
       context do
    assert {:ok, validated, meta} = ObjectValidator.validate(context.delete, [])
    assert validated["object"] == context.stamp
    assert meta[:quote_revocation_document]["interactingObject"] == context.quote.data["id"]
    assert {:ok, _, _} = SideEffects.handle(%Activity{data: validated}, meta)
    assert Repo.get!(QuoteAuthorization, context.record.id).state == "revoked"
    assert Repo.get!(Object, context.quote.id).data["type"] == "Note"
    assert Repo.get!(Object, context.target.id).data["type"] == "Note"
  end

  test "a minimal Tombstone identifies the same stamp", context do
    tombstone = %{"type" => "Tombstone", "id" => context.stamp}

    assert {:ok, validated, meta} =
             ObjectValidator.validate(Map.put(context.delete, "object", tombstone), [])

    assert validated["object"] == tombstone
    assert meta[:quote_revocation_document]["id"] == context.stamp
  end

  test "the full incoming pipeline commits revocation without exposing reconstructed relationships",
       context do
    assert {:ok, activity, meta} = Pipeline.common_pipeline(context.delete, local: false)
    assert activity.data["object"] == context.stamp
    assert Repo.get!(Activity, activity.id).data["object"] == context.stamp
    refute Keyword.has_key?(meta, :quote_revocation_document)
    assert Repo.get!(QuoteAuthorization, context.record.id).state == "revoked"
    assert Repo.get!(Object, context.quote.id).data["type"] == "Note"
    assert Repo.get!(Object, context.target.id).data["type"] == "Note"
  end

  test "the pipeline rejects a mismatched author without committing an activity", context do
    stranger = insert(:user)
    delete = Map.put(context.delete, "actor", stranger.ap_id)
    assert {:error, _} = Pipeline.common_pipeline(delete, local: false)
    assert is_nil(Activity.get_by_ap_id(delete["id"]))
    assert Repo.get!(QuoteAuthorization, context.record.id).state == "accepted"
  end

  test "an ambiguous stamp does not select an arbitrary accepted grant", context do
    another_quote =
      insert(:note,
        data: %{
          "id" => context.quote.data["id"] <> "-other",
          "type" => "Note",
          "actor" => context.quote.data["actor"]
        }
      )

    context.record
    |> Map.from_struct()
    |> Map.put(:quote_object_id, another_quote.id)
    |> then(&QuoteAuthorization.changeset(%QuoteAuthorization{}, &1))
    |> Repo.insert!()

    assert :not_found =
             QuoteAuthorization.revocation_document(context.stamp, context.author.ap_id)

    assert Repo.get!(QuoteAuthorization, context.record.id).state == "accepted"
  end

  test "a different author cannot resolve the grant", context do
    stranger = insert(:user)
    assert :not_found = QuoteAuthorization.revocation_document(context.stamp, stranger.ap_id)

    assert {:error, _} =
             ObjectValidator.validate(Map.put(context.delete, "actor", stranger.ap_id), [])

    assert Repo.get!(QuoteAuthorization, context.record.id).state == "accepted"
  end

  test "unknown URIs and unaccepted grants are not reconstructed", context do
    assert :not_found =
             QuoteAuthorization.revocation_document(
               context.stamp <> "-unknown",
               context.author.ap_id
             )

    context.record |> Ecto.Changeset.change(state: "pending") |> Repo.update!()

    assert :not_found =
             QuoteAuthorization.revocation_document(context.stamp, context.author.ap_id)
  end
end

# end of quote_revocation_uri_test.exs
