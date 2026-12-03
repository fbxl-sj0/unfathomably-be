# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Quote authorization state transitions must not expose stale grant metadata.
# Request delivery and remote authorization verification are tested elsewhere.
defmodule Pleroma.QuoteAuthorizationStateTest do
  use Pleroma.DataCase

  import Pleroma.Factory

  alias Pleroma.QuoteAuthorization
  alias Pleroma.Repo
  alias Pleroma.Workers.QuoteAuthorizationWorker

  test "revoking a quote clears its stored and mirrored authorization URI" do
    quoted_actor = insert(:user)
    quote_actor = insert(:user)

    target =
      insert(:note,
        data: %{
          "id" => "https://local.example/objects/quoted-for-revocation",
          "type" => "Note",
          "actor" => quoted_actor.ap_id,
          "quotesCount" => 1
        }
      )

    authorization = "https://local.example/quote-authorizations/grant"

    quote =
      insert(:note,
        data: %{
          "id" => "https://remote.example/objects/quote-for-revocation",
          "type" => "Note",
          "actor" => quote_actor.ap_id,
          "quoteUrl" => target.data["id"],
          "quoteState" => "accepted",
          "quoteAuthorization" => authorization
        }
      )

    record =
      Repo.insert!(
        QuoteAuthorization.changeset(%QuoteAuthorization{}, %{
          quote_object_id: quote.id,
          quoted_object_id: target.id,
          quote_actor: quote_actor.ap_id,
          quoted_actor: quoted_actor.ap_id,
          authorization_ap_id: authorization,
          state: "accepted",
          policy: "public",
          local: false
        })
      )

    assert {:ok, updated_quote} = QuoteAuthorization.transition(record, "revoked")
    assert updated_quote.data["quoteState"] == "revoked"
    refute Map.has_key?(updated_quote.data, "quoteAuthorization")
    assert QuoteAuthorization.get_by_quote_object(quote).authorization_ap_id == nil
  end

  test "a delayed remote verification cannot revive a revoked quote" do
    quoted_actor = insert(:user)
    quote_actor = insert(:user)
    authorization = "https://remote.example/quote-authorizations/late-grant"

    target =
      insert(:note,
        data: %{
          "id" => "https://remote.example/objects/quoted-before-revocation",
          "type" => "Note",
          "actor" => quoted_actor.ap_id
        }
      )

    quote =
      insert(:note,
        data: %{
          "id" => "https://remote.example/objects/quote-before-revocation",
          "type" => "Note",
          "actor" => quote_actor.ap_id,
          "quoteUrl" => target.data["id"],
          "quoteAuthorization" => authorization
        }
      )

    record =
      Repo.insert!(
        QuoteAuthorization.changeset(%QuoteAuthorization{}, %{
          quote_object_id: quote.id,
          quoted_object_id: target.id,
          quote_actor: quote_actor.ap_id,
          quoted_actor: quoted_actor.ap_id,
          state: "pending",
          policy: "manual",
          local: false
        })
      )

    assert {:ok, _quote} = QuoteAuthorization.transition(record, "revoked")

    assert {:error, :stale_quote_authorization} =
             QuoteAuthorization.transition(record, "accepted", authorization,
               allowed_from: ["pending", "rejected"]
             )

    assert QuoteAuthorization.get_by_quote_object(quote).state == "revoked"

    assert :discard =
             QuoteAuthorizationWorker.perform(%Oban.Job{
               args: %{"quote_object_id" => quote.id, "authorization" => authorization}
             })
  end

  test "a delayed grant cannot accept a quote after its authorization URI changes" do
    quoted_actor = insert(:user)
    quote_actor = insert(:user)
    authorization = "https://remote.example/quote-authorizations/original-grant"

    target =
      insert(:note,
        data: %{
          "id" => "https://remote.example/objects/authorization-race-target",
          "type" => "Note",
          "actor" => quoted_actor.ap_id
        }
      )

    quote_object =
      insert(:note,
        data: %{
          "id" => "https://remote.example/objects/authorization-race-quote",
          "type" => "Note",
          "actor" => quote_actor.ap_id,
          "quoteUrl" => target.data["id"],
          "quoteAuthorization" => authorization
        }
      )

    record =
      Repo.insert!(
        QuoteAuthorization.changeset(%QuoteAuthorization{}, %{
          quote_object_id: quote_object.id,
          quoted_object_id: target.id,
          quote_actor: quote_actor.ap_id,
          quoted_actor: quoted_actor.ap_id,
          state: "pending",
          policy: "manual",
          local: false
        })
      )

    replacement = "https://remote.example/quote-authorizations/replacement-grant"

    {:ok, _quote_object} =
      quote_object
      |> Pleroma.Object.change(%{
        data: Map.put(quote_object.data, "quoteAuthorization", replacement)
      })
      |> Pleroma.Object.update_and_set_cache()

    assert {:error, :stale_quote_authorization} =
             QuoteAuthorization.transition(record, "accepted", authorization,
               allowed_from: ["pending"],
               expected_quote_authorization: authorization
             )

    assert QuoteAuthorization.get_by_quote_object(quote_object).state == "pending"
  end

  test "a delayed grant cannot accept a quote that changed targets" do
    quoted_actor = insert(:user)
    quote_actor = insert(:user)

    original_target =
      insert(:note,
        data: %{
          "id" => "https://remote.example/objects/original-target",
          "type" => "Note",
          "actor" => quoted_actor.ap_id
        }
      )

    new_target =
      insert(:note,
        data: %{
          "id" => "https://remote.example/objects/new-target",
          "type" => "Note",
          "actor" => quoted_actor.ap_id
        }
      )

    quote =
      insert(:note,
        data: %{
          "id" => "https://remote.example/objects/retargeted-quote",
          "type" => "Note",
          "actor" => quote_actor.ap_id,
          "quoteUrl" => original_target.data["id"]
        }
      )

    record =
      Repo.insert!(
        QuoteAuthorization.changeset(%QuoteAuthorization{}, %{
          quote_object_id: quote.id,
          quoted_object_id: original_target.id,
          quote_actor: quote_actor.ap_id,
          quoted_actor: quoted_actor.ap_id,
          state: "pending",
          policy: "manual",
          local: false
        })
      )

    {:ok, _quote} =
      quote
      |> Pleroma.Object.change(%{data: Map.put(quote.data, "quoteUrl", new_target.data["id"])})
      |> Pleroma.Object.update_and_set_cache()

    assert {:error, :stale_quote_authorization} =
             QuoteAuthorization.transition(record, "accepted", "https://remote.example/grant",
               allowed_from: ["pending"]
             )

    assert QuoteAuthorization.get_by_quote_object(quote).state == "pending"
  end

  test "a delayed grant does not crash when its ledger row was removed" do
    quoted_actor = insert(:user)
    quote_actor = insert(:user)

    target =
      insert(:note,
        data: %{
          "id" => "https://remote.example/objects/removed-grant-target",
          "type" => "Note",
          "actor" => quoted_actor.ap_id
        }
      )

    quote =
      insert(:note,
        data: %{
          "id" => "https://remote.example/objects/removed-grant-quote",
          "type" => "Note",
          "actor" => quote_actor.ap_id,
          "quoteUrl" => target.data["id"]
        }
      )

    record =
      Repo.insert!(
        QuoteAuthorization.changeset(%QuoteAuthorization{}, %{
          quote_object_id: quote.id,
          quoted_object_id: target.id,
          quote_actor: quote_actor.ap_id,
          quoted_actor: quoted_actor.ap_id,
          state: "pending",
          policy: "manual",
          local: false
        })
      )

    Repo.delete!(record)

    assert {:error, :stale_quote_authorization} =
             QuoteAuthorization.transition(record, "accepted", "https://remote.example/grant",
               allowed_from: ["pending"]
             )
  end
end

# end of quote_authorization_state_test.exs
