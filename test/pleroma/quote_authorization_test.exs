# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.QuoteAuthorizationTest do
  use Pleroma.DataCase
  use Oban.Testing, repo: Pleroma.Repo

  import Pleroma.Factory

  alias Pleroma.QuoteAuthorization
  alias Pleroma.Repo
  alias Pleroma.Workers.QuoteAuthorizationTargetDeleteWorker
  alias Pleroma.Workers.QuoteAuthorizationWorker

  test "deleting a quoted post queues accepted local grant revocation" do
    author = insert(:user)
    quoter = insert(:user, local: false)

    target =
      insert(:note,
        data: %{
          "id" => author.ap_id <> "/posts/target",
          "type" => "Note",
          "actor" => author.ap_id
        }
      )

    quote =
      insert(:note,
        data: %{
          "id" => quoter.ap_id <> "/posts/quote",
          "type" => "Note",
          "actor" => quoter.ap_id,
          "quoteUrl" => target.data["id"]
        }
      )

    Repo.insert!(
      QuoteAuthorization.changeset(%QuoteAuthorization{}, %{
        quote_object_id: quote.id,
        quoted_object_id: target.id,
        quote_actor: quoter.ap_id,
        quoted_actor: author.ap_id,
        authorization_ap_id: QuoteAuthorization.authorization_uri(quote),
        state: "accepted",
        policy: "manual",
        local: false
      })
    )

    assert :ok = QuoteAuthorization.enqueue_target_revocations(target)

    assert_enqueued(
      worker: QuoteAuthorizationTargetDeleteWorker,
      args: %{"quoted_object_id" => target.id}
    )
  end

  test "first import enqueues verification for a remote quote authorization" do
    quoted_actor = insert(:user)
    quote_actor = insert(:user)
    authorization = "https://remote.example/quote-authorizations/1"

    quoted_object =
      insert(:note,
        data: %{
          "id" => "https://remote.example/objects/quoted-on-import",
          "type" => "Note",
          "actor" => quoted_actor.ap_id,
          "to" => ["https://www.w3.org/ns/activitystreams#Public"],
          "interactionPolicy" => %{
            "canQuote" => %{
              "automaticApproval" => ["https://www.w3.org/ns/activitystreams#Public"]
            }
          }
        }
      )

    quote_object =
      insert(:note,
        data: %{
          "id" => "https://remote.example/objects/quote-on-import",
          "type" => "Note",
          "actor" => quote_actor.ap_id,
          "quoteUrl" => quoted_object.data["id"],
          "quoteAuthorization" => authorization,
          "to" => ["https://www.w3.org/ns/activitystreams#Public"]
        }
      )

    assert {:ok, registered_object, false} = QuoteAuthorization.register(quote_object, false)
    assert registered_object.data["quoteState"] == "pending"

    assert_enqueued(
      worker: QuoteAuthorizationWorker,
      args: %{
        "quote_object_id" => quote_object.id,
        "authorization" => authorization
      }
    )
  end

  test "legacy public quotes remain accepted without permission extensions" do
    quoted_actor = insert(:user)
    quote_actor = insert(:user)

    quoted_object =
      insert(:note,
        data: %{
          "id" => "https://legacy.example/objects/quoted",
          "type" => "Note",
          "actor" => quoted_actor.ap_id,
          "to" => ["https://www.w3.org/ns/activitystreams#Public"]
        }
      )

    quote_object =
      insert(:note,
        data: %{
          "id" => "https://legacy.example/objects/quote",
          "type" => "Note",
          "actor" => quote_actor.ap_id,
          "quoteUrl" => quoted_object.data["id"],
          "to" => ["https://www.w3.org/ns/activitystreams#Public"]
        }
      )

    assert {:ok, registered_object, true} = QuoteAuthorization.register(quote_object, false)
    assert registered_object.data["quoteState"] == "accepted"
    refute_enqueued(worker: QuoteAuthorizationWorker)
  end

  test "requeues a bounded stranded remote authorization only once" do
    quoted_actor = insert(:user)
    quote_actor = insert(:user)
    authorization = "https://stranded.example/quote-authorizations/1"

    quoted_object =
      insert(:note,
        data: %{
          "id" => "https://stranded.example/objects/quoted",
          "type" => "Note",
          "actor" => quoted_actor.ap_id
        }
      )

    quote_object =
      insert(:note,
        data: %{
          "id" => "https://stranded.example/objects/quote",
          "type" => "Note",
          "actor" => quote_actor.ap_id,
          "quoteUrl" => quoted_object.data["id"],
          "quoteAuthorization" => authorization,
          "quoteState" => "pending"
        }
      )

    Repo.insert!(
      QuoteAuthorization.changeset(%QuoteAuthorization{}, %{
        quote_object_id: quote_object.id,
        quoted_object_id: quoted_object.id,
        quote_actor: quote_actor.ap_id,
        quoted_actor: quoted_actor.ap_id,
        state: "pending",
        policy: "public",
        local: false
      })
    )

    assert 1 = QuoteAuthorization.requeue_stranded_remote_authorizations(10, 2)

    assert_enqueued(
      worker: QuoteAuthorizationWorker,
      args: %{
        "quote_object_id" => quote_object.id,
        "authorization" => authorization
      }
    )

    assert 0 = QuoteAuthorization.requeue_stranded_remote_authorizations(10, 2)

    # Simulate terminal-job pruning. Recovery must not forget the last attempt.
    Repo.delete_all(Oban.Job)
    assert 0 = QuoteAuthorization.requeue_stranded_remote_authorizations(10, 2)

    record = QuoteAuthorization.get_by_quote_object(quote_object)

    yesterday =
      NaiveDateTime.utc_now()
      |> NaiveDateTime.add(-86_401, :second)
      |> NaiveDateTime.truncate(:second)

    record
    |> Ecto.Changeset.change(verification_attempted_at: yesterday)
    |> Repo.update!()

    assert 1 = QuoteAuthorization.requeue_stranded_remote_authorizations(10, 2)
  end

  test "an implicit update can enqueue verification without changing quote targets" do
    quoted_actor = insert(:user)
    quote_actor = insert(:user)

    quoted_object =
      insert(:note,
        data: %{
          "id" => "https://local.example/objects/quoted",
          "type" => "Note",
          "actor" => quoted_actor.ap_id,
          "content" => "Quoted post"
        }
      )

    quote_object =
      insert(:note,
        data: %{
          "id" => "https://remote.example/objects/quote",
          "type" => "Note",
          "actor" => quote_actor.ap_id,
          "content" => "Quoted commentary",
          "quoteUrl" => quoted_object.data["id"],
          "quoteState" => "pending"
        }
      )

    Repo.insert!(
      QuoteAuthorization.changeset(%QuoteAuthorization{}, %{
        quote_object_id: quote_object.id,
        quoted_object_id: quoted_object.id,
        quote_actor: quote_actor.ap_id,
        quoted_actor: quoted_actor.ap_id,
        state: "pending",
        policy: "manual",
        local: false
      })
    )

    authorization = "https://local.example/quote-authorizations/1"

    updated_data =
      quote_object.data
      |> Map.put("quoteAuthorization", authorization)

    assert :ok = QuoteAuthorization.reconcile_implicit_update(quote_object, updated_data)

    assert_enqueued(
      worker: QuoteAuthorizationWorker,
      args: %{
        "quote_object_id" => quote_object.id,
        "authorization" => authorization
      }
    )
  end

  test "an implicit update cannot swap the quote target while adding authorization" do
    quoted_object = insert(:note)
    quote_object = insert(:note, data: %{"quoteUrl" => quoted_object.data["id"]})

    Repo.insert!(
      QuoteAuthorization.changeset(%QuoteAuthorization{}, %{
        quote_object_id: quote_object.id,
        quoted_object_id: quoted_object.id,
        quote_actor: "https://remote.example/users/alice",
        quoted_actor: "https://local.example/users/bob",
        state: "pending",
        policy: "manual",
        local: false
      })
    )

    updated_data = %{
      "quoteUrl" => "https://local.example/objects/another",
      "quoteAuthorization" => "https://local.example/quote-authorizations/2"
    }

    assert :ok = QuoteAuthorization.reconcile_implicit_update(quote_object, updated_data)
    refute_enqueued(worker: QuoteAuthorizationWorker)
  end

  test "withdrawing a quote retires its grant and clears stale quote state" do
    quoted_object = insert(:note)
    quote_object = insert(:note)

    quote_data =
      quote_object.data
      |> Map.put("quoteUrl", quoted_object.data["id"])
      |> Map.put("quoteState", "accepted")

    {:ok, quote_object} =
      quote_object
      |> Pleroma.Object.change(%{data: quote_data})
      |> Pleroma.Object.update_and_set_cache()

    authorization = QuoteAuthorization.authorization_uri(quote_object)
    _ = Pleroma.Object.increase_quotes_count(quoted_object.data["id"])

    Pleroma.Repo.insert!(
      QuoteAuthorization.changeset(%QuoteAuthorization{}, %{
        quote_object_id: quote_object.id,
        quoted_object_id: quoted_object.id,
        quote_actor: quote_object.data["actor"],
        quoted_actor: quoted_object.data["actor"],
        authorization_ap_id: authorization,
        state: "accepted",
        policy: "legacy",
        local: false
      })
    )

    {:ok, _quote_object} =
      quote_object
      |> Pleroma.Object.change(%{data: Map.delete(quote_object.data, "quoteUrl")})
      |> Pleroma.Object.update_and_set_cache()

    assert :ok = QuoteAuthorization.reconcile_withdrawn_quote(quote_object, %{"quoteUrl" => nil})

    record = QuoteAuthorization.get_by_quote_object(quote_object)
    assert record.state == "revoked"
    assert is_nil(record.authorization_ap_id)

    updated_quote = Pleroma.Object.get_by_ap_id(quote_object.data["id"])
    refute Map.has_key?(updated_quote.data, "quoteState")
    refute Map.has_key?(updated_quote.data, "quoteRequest")
    assert {:error, :not_found} = QuoteAuthorization.authorization_document(updated_quote)

    document = %{
      "type" => "QuoteAuthorization",
      "id" => authorization,
      "attributedTo" => quoted_object.data["actor"],
      "interactingObject" => quote_object.data["id"],
      "interactionTarget" => quoted_object.data["id"]
    }

    refute Pleroma.Web.ActivityPub.QuotePolicy.valid_authorization?(
             document,
             authorization,
             updated_quote,
             quoted_object
           )
  end

  test "private authorization documents are limited to the quote participants" do
    quoted_actor = insert(:user)
    quote_actor = insert(:user)
    unrelated_actor = insert(:user)

    quoted_object =
      insert(:note,
        user: quoted_actor,
        data: %{
          "id" => "https://local.example/objects/private-quoted",
          "type" => "Note",
          "actor" => quoted_actor.ap_id,
          "to" => [quote_actor.ap_id],
          "cc" => []
        }
      )

    quote_object =
      insert(:note,
        user: quote_actor,
        data: %{
          "id" => "https://local.example/objects/private-quote",
          "type" => "Note",
          "actor" => quote_actor.ap_id,
          "quoteUrl" => quoted_object.data["id"],
          "to" => [quoted_actor.ap_id],
          "cc" => []
        }
      )

    Repo.insert!(
      QuoteAuthorization.changeset(%QuoteAuthorization{}, %{
        quote_object_id: quote_object.id,
        quoted_object_id: quoted_object.id,
        quote_actor: quote_actor.ap_id,
        quoted_actor: quoted_actor.ap_id,
        authorization_ap_id: QuoteAuthorization.authorization_uri(quote_object),
        state: "accepted",
        policy: "manual",
        local: true
      })
    )

    assert {:ok, _document} =
             QuoteAuthorization.authorization_document_for_requester(
               quote_object,
               quote_actor
             )

    assert {:ok, _document} =
             QuoteAuthorization.authorization_document_for_requester(
               quote_object,
               quoted_actor
             )

    assert {:error, :not_found} =
             QuoteAuthorization.authorization_document_for_requester(
               quote_object,
               unrelated_actor
             )

    assert {:error, :not_found} =
             QuoteAuthorization.authorization_document_for_requester(quote_object, nil)
  end

  test "treats an empty remote quote state as ordinary public quote behavior" do
    assert QuoteAuthorization.visible_state?(%{"quoteState" => ""})
    assert QuoteAuthorization.visible_state?(%{"quoteState" => nil})
    assert QuoteAuthorization.visible_state?(%{})
    assert QuoteAuthorization.visible_state?(%{"quoteState" => "accepted"})
    refute QuoteAuthorization.visible_state?(%{"quoteState" => "pending"})
    refute QuoteAuthorization.visible_state?(%{"quoteState" => "rejected"})
  end
end

# end of quote_authorization_test.exs
