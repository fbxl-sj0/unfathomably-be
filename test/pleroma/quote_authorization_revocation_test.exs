# Unfathomably quote revocation regressions.
# File: quote_authorization_revocation_test.exs
# Covers unseen quotes and existing-grant authority without remote fetches.
# Does not weaken inbox signature validation or manufacture quoting posts.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.QuoteAuthorizationRevocationTest do
  use Pleroma.DataCase

  import Mock
  import Pleroma.Factory

  alias Pleroma.HTTP
  alias Pleroma.QuoteAuthorization
  alias Pleroma.Web.ActivityPub.Pipeline

  require Pleroma.Constants

  setup do
    author = insert(:user, local: false)
    quoter = insert(:user, local: false)

    target =
      insert(:note,
        data: %{
          "id" => author.ap_id <> "/statuses/target",
          "type" => "Note",
          "actor" => author.ap_id,
          "content" => "Target",
          "to" => [Pleroma.Constants.as_public()],
          "cc" => []
        }
      )

    quote =
      insert(:note,
        data: %{
          "id" => quoter.ap_id <> "/statuses/quote",
          "type" => "Note",
          "actor" => quoter.ap_id,
          "content" => "Quote",
          "quoteUrl" => target.data["id"],
          "to" => [Pleroma.Constants.as_public()],
          "cc" => []
        }
      )

    document = %{
      "id" => author.ap_id <> "/quote_authorizations/one",
      "type" => "QuoteAuthorization",
      "attributedTo" => author.ap_id,
      "interactingObject" => quote.data["id"],
      "interactionTarget" => target.data["id"]
    }

    record =
      Repo.insert!(
        QuoteAuthorization.changeset(%QuoteAuthorization{}, %{
          quote_object_id: quote.id,
          quoted_object_id: target.id,
          quote_actor: quoter.ap_id,
          quoted_actor: author.ap_id,
          authorization_ap_id: document["id"],
          state: "accepted",
          policy: "automatic",
          local: false
        })
      )

    %{author: author, quote: quote, document: document, record: record}
  end

  test "an unseen quote needs no fetch or retry", %{document: document, record: record} do
    document = Map.put(document, "interactingObject", "https://unseen.example/posts/one")

    with_mock HTTP, get: fn _, _, _ -> flunk("revocation fetched an unseen quote") end do
      assert {:ok, nil} = QuoteAuthorization.revoke_from_document(document)
    end

    assert Repo.get!(QuoteAuthorization, record.id).state == "accepted"
  end

  test "incoming deletion of an unseen grant passes the complete pipeline", context do
    document = Map.put(context.document, "interactingObject", "https://unseen.example/posts/two")
    activity = deletion(document, context.author.ap_id)

    with_mock HTTP, get: fn _, _, _ -> flunk("unseen revocation fetched a remote object") end do
      assert {:ok, result, _meta} = Pipeline.common_pipeline(activity, local: false)
      assert result.data["object"]["id"] == document["id"]
    end
  end

  test "the pipeline still rejects a forged revocation author", context do
    stranger = insert(:user, local: false)

    document =
      Map.put(context.document, "interactingObject", "https://unseen.example/posts/three")

    assert {:error, _reason} =
             Pipeline.common_pipeline(deletion(document, stranger.ap_id), local: false)

    assert Repo.get!(QuoteAuthorization, context.record.id).state == "accepted"
  end

  test "a matching existing grant is revoked", %{document: document, record: record} do
    assert {:ok, _quote} = QuoteAuthorization.revoke_from_document(document)
    assert Repo.get!(QuoteAuthorization, record.id).state == "revoked"
  end

  test "an existing grant still requires its author and target", context do
    for {field, value} <- [
          {"attributedTo", "https://stranger.example/users/one"},
          {"interactionTarget", "https://other.example/posts/one"}
        ] do
      assert {:error, :invalid_quote_revocation} =
               QuoteAuthorization.revoke_from_document(Map.put(context.document, field, value))
    end

    assert Repo.get!(QuoteAuthorization, context.record.id).state == "accepted"
  end

  test "a known quote without a ledger is not silently accepted", context do
    Repo.delete!(context.record)

    assert {:error, :invalid_quote_revocation} =
             QuoteAuthorization.revoke_from_document(context.document)
  end

  defp deletion(document, actor) do
    %{
      "id" => document["id"] <> "#delete",
      "type" => "Delete",
      "actor" => actor,
      "object" => document,
      "to" => [Pleroma.Constants.as_public()],
      "cc" => []
    }
  end
end

# end of quote_authorization_revocation_test.exs
