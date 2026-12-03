# Pleroma: A lightweight social networking server
# Copyright (C) 2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: quote_stamp_update_test.exs
# Purpose: Distinguish explicit stamp withdrawal from partial object Updates.
# Responsibilities: Wire semantics, grant retirement and retained quote identity.
# This file does not authenticate HTTP requests or grant replacement stamps.

defmodule Pleroma.QuoteStampUpdateTest do
  use Pleroma.DataCase

  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Object.Updater
  alias Pleroma.QuoteAuthorization
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.Pipeline

  @stamp "https://author.example/authorizations/1"
  @target "https://author.example/posts/target"

  test "explicit null removes an existing stamp without dropping the quote target" do
    original = %{
      "quoteAuthorization" => @stamp,
      "quoteUrl" => @target,
      "quoteState" => "accepted"
    }

    result = Updater.update_content_fields(original, %{"quoteAuthorization" => nil})
    assert result.data["quoteUrl"] == @target
    refute Map.has_key?(result.data, "quoteAuthorization")
    assert result.data["quoteState"] == "revoked"
    assert result.updated and result.edited
  end

  test "omission preserves an accepted stamp" do
    original = %{
      "quoteAuthorization" => @stamp,
      "quoteUrl" => @target,
      "quoteState" => "accepted"
    }

    result = Updater.update_content_fields(original, %{"content" => "Edited text"})
    assert result.data["quoteAuthorization"] == @stamp
    assert result.data["quoteState"] == "accepted"
  end

  test "an arbitrary replacement stamp is not adopted as permission" do
    original = %{
      "quoteAuthorization" => @stamp,
      "quoteUrl" => @target,
      "quoteState" => "accepted"
    }

    result =
      Updater.update_content_fields(original, %{"quoteAuthorization" => @stamp <> "-other"})

    assert result.data["quoteAuthorization"] == @stamp
    assert result.data["quoteState"] == "accepted"
  end

  test "explicit null without a previous stamp preserves legacy behavior" do
    original = %{"quoteUrl" => @target}
    result = Updater.update_content_fields(original, %{"quoteAuthorization" => nil})
    refute Map.has_key?(result.data, "quoteState")
    assert result.data["quoteUrl"] == @target
  end

  test "the incoming pipeline retires the ledger while retaining both posts" do
    author = insert(:user, local: false, ap_id: "https://author.example/users/author")
    quoter = insert(:user, local: false, ap_id: "https://quoter.example/users/quoter")
    target = insert(:note, user: author, data: %{"id" => @target})

    quote =
      insert(:note,
        user: quoter,
        data: %{
          "id" => quoter.ap_id <> "/posts/quote",
          "quoteUrl" => @target,
          "quoteAuthorization" => @stamp,
          "quoteState" => "accepted"
        }
      )

    record =
      Repo.insert!(
        QuoteAuthorization.changeset(%QuoteAuthorization{}, %{
          quote_object_id: quote.id,
          quoted_object_id: target.id,
          quote_actor: quoter.ap_id,
          quoted_actor: author.ap_id,
          authorization_ap_id: @stamp,
          state: "accepted",
          policy: "manual",
          local: false
        })
      )

    object =
      quote.data
      |> Map.put("quoteAuthorization", nil)
      |> Map.put("updated", DateTime.to_iso8601(DateTime.add(DateTime.utc_now(), 1)))

    update = %{
      "id" => quoter.ap_id <> "/updates/withdraw-stamp",
      "type" => "Update",
      "actor" => quoter.ap_id,
      "object" => object,
      "to" => quote.data["to"],
      "cc" => quote.data["cc"] || []
    }

    assert {:ok, activity, _} = Pipeline.common_pipeline(update, local: false)
    assert Map.has_key?(activity.data["object"], "quoteAuthorization")
    assert is_nil(activity.data["object"]["quoteAuthorization"])
    assert Repo.get!(QuoteAuthorization, record.id).state == "revoked"
    stored = Repo.get!(Object, quote.id)
    assert stored.data["type"] == "Note"
    assert stored.data["quoteUrl"] == @target
    assert stored.data["quoteState"] == "revoked"
    refute Map.has_key?(stored.data, "quoteAuthorization")
    assert Repo.get!(Object, target.id).data["type"] == "Note"
  end
end

# end of quote_stamp_update_test.exs
