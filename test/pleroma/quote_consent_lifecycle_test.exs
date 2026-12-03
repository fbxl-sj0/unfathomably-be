# Project: Unfathomably quote-consent regressions
# File: quote_consent_lifecycle_test.exs
# Purpose: Exercise grant revocation and durable quote-response handling.
# Responsibilities: Test the real pipeline, locked transitions and queue failures.
# This file does not contact peers or manufacture production posts.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.QuoteConsentLifecycleTest do
  use Pleroma.DataCase

  import Ecto.Query
  import Mock
  import Pleroma.Factory, only: [insert: 2]

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.QuoteAuthorization
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Web.ActivityPub.SideEffects
  alias Pleroma.Workers.QuoteAuthorizationWorker

  require Pleroma.Constants

  setup do
    fixture()
  end

  test "the full pipeline rejects another request for a revoked quote", context do
    assert {:ok, _quote} = QuoteAuthorization.transition(context.record, "revoked")
    request = request_data(context)

    assert {:ok, _activity, _meta} = Pipeline.common_pipeline(request, local: false)
    assert responses(request["id"]) == ["Reject"]
    assert_revoked(context)
    assert {:error, :not_found} = QuoteAuthorization.authorization_document(context.quote)
  end

  test "manual policy does not reset an already revoked quote", context do
    assert {:ok, _quote} = QuoteAuthorization.transition(context.record, "revoked")

    policy = %{"canQuote" => %{"automaticApproval" => [], "manualApproval" => [public()]}}
    target = Repo.get!(Object, context.target.id)
    data = Map.put(target.data, "interactionPolicy", policy)

    assert {:ok, _target} =
             Object.update_and_set_cache(Object.change(context.target, %{data: data}))

    request = stored_request(context)
    assert {:ok, _quote} = QuoteAuthorization.handle_request(request)
    assert responses(request.data["id"]) == ["Reject"]
    assert_revoked(context)
  end

  for state <- ~w[pending accepted rejected] do
    test "a stale caller cannot change revoked state to #{state}", context do
      assert {:ok, _quote} = QuoteAuthorization.transition(context.record, "revoked")

      assert {:error, :stale_quote_authorization} =
               QuoteAuthorization.transition(context.record, unquote(state), context.stamp)

      assert_revoked(context)
    end
  end

  test "repeated revocation does not decrement the count again", context do
    assert {:ok, _quote} = QuoteAuthorization.transition(context.record, "revoked")
    assert {:ok, _quote} = QuoteAuthorization.transition(context.record, "revoked")
    assert_revoked(context)
  end

  test "revocation of one quote does not ban another quote by the same actor", context do
    assert {:ok, _quote} = QuoteAuthorization.transition(context.record, "revoked")

    quote =
      insert(:note,
        data: Map.put(context.quote.data, "id", context.quoter.ap_id <> "/quotes/new")
      )

    request = stored_request(%{context | quote: quote})

    assert {:ok, _quote} = QuoteAuthorization.handle_request(request)
    assert responses(request.data["id"]) == ["Accept"]
    assert Repo.get!(QuoteAuthorization, context.record.id).state == "revoked"
    assert QuoteAuthorization.get_by_quote_object(quote).state == "accepted"
  end

  test "an Accept is not acknowledged when verification cannot be queued" do
    context = pending_remote_grant()

    with_mock QuoteAuthorizationWorker, enqueue: fn _, _ -> {:error, :queue_down} end do
      assert {:error, :queue_down} =
               QuoteAuthorization.accept_from_activity(
                 context.request,
                 context.author.ap_id,
                 context.stamp
               )
    end

    assert Repo.get!(QuoteAuthorization, context.record.id).state == "pending"
  end

  test "the full Accept pipeline rolls back a failed verification handoff" do
    context = pending_remote_grant()
    data = response_data(context, "Accept")

    with_mock QuoteAuthorizationWorker, enqueue: fn _, _ -> {:error, :queue_down} end do
      assert {:error, _reason} = Pipeline.common_pipeline(data, local: false)
    end

    assert is_nil(Activity.get_by_ap_id(data["id"]))
    assert Repo.get!(QuoteAuthorization, context.record.id).state == "pending"

    # The same wire activity must execute its handoff after recovery rather
    # than be skipped as an already-persisted response.
    assert {:ok, _activity, _meta} = Pipeline.common_pipeline(data, local: false)
    quote_id = to_string(context.quote.id)

    assert Repo.exists?(
             from(job in Oban.Job,
               where:
                 job.worker == "Pleroma.Workers.QuoteAuthorizationWorker" and
                   fragment("?->>'quote_object_id' = ?", job.args, ^quote_id)
             )
           )
  end

  test "a uniqueness-conflict job still counts as a durable handoff" do
    context = pending_remote_grant()

    with_mock QuoteAuthorizationWorker,
      enqueue: fn _, _ -> {:ok, %Oban.Job{conflict?: true}} end do
      assert {:ok, _quote} =
               QuoteAuthorization.accept_from_activity(
                 context.request,
                 context.author.ap_id,
                 context.stamp
               )
    end
  end

  test "Accept side effects propagate a quote helper error" do
    context = pending_remote_grant()
    response = %Activity{data: response_data(context, "Accept")}

    with_mock QuoteAuthorizationWorker, enqueue: fn _, _ -> {:error, :queue_down} end do
      assert {:error, :queue_down} = SideEffects.handle(response, [])
    end
  end

  test "Reject side effects propagate a mismatched quote request" do
    context = pending_remote_grant()
    response = %Activity{data: response_data(context, "Reject")}
    Repo.delete!(context.record)

    assert {:error, :invalid_quote_reject} = SideEffects.handle(response, [])
  end

  test "a rejection after revocation leaves the deny record intact", context do
    request = stored_request(context)
    record = set_request(context.record, request)
    assert {:ok, _quote} = QuoteAuthorization.transition(record, "revoked")
    assert {:ok, _quote} = QuoteAuthorization.reject_from_activity(request, context.author.ap_id)
    assert_revoked(context)
  end

  test "deleting an unrelated stamp cannot revoke the current grant", context do
    document = Map.put(document(context), "id", context.author.ap_id <> "/grants/other")
    assert {:error, :invalid_quote_revocation} = QuoteAuthorization.revoke_from_document(document)
    assert Repo.get!(QuoteAuthorization, context.record.id).state == "accepted"
  end

  test "a stamp Delete remains idempotent after a valid revocation", context do
    assert {:ok, _quote} = QuoteAuthorization.revoke_from_document(document(context))
    assert {:ok, _quote} = QuoteAuthorization.revoke_from_document(document(context))
    assert_revoked(context)
  end

  test "malformed revocations are ordinary errors, not function-clause crashes", context do
    for value <- [
          nil,
          %{},
          Map.delete(document(context), "id"),
          Map.put(document(context), "type", "Note")
        ] do
      assert {:error, :invalid_quote_revocation} = QuoteAuthorization.revoke_from_document(value)
    end

    assert Repo.get!(QuoteAuthorization, context.record.id).state == "accepted"
  end

  test "a stale Delete cannot revoke a replacement grant under the row lock", context do
    replacement = context.author.ap_id <> "/grants/replacement"
    context.record |> Ecto.Changeset.change(authorization_ap_id: replacement) |> Repo.update!()

    assert {:error, :stale_quote_authorization} =
             QuoteAuthorization.transition(context.record, "revoked", nil,
               expected_authorization: context.stamp
             )

    assert Repo.get!(QuoteAuthorization, context.record.id).authorization_ap_id == replacement
    assert Repo.get!(QuoteAuthorization, context.record.id).state == "accepted"
  end

  defp fixture(opts \\ []) do
    author = insert(:user, local: Keyword.get(opts, :author_local, true))
    quoter = insert(:user, local: Keyword.get(opts, :quoter_local, false))
    state = Keyword.get(opts, :state, "accepted")

    target =
      insert(:note,
        user: author,
        data: %{
          "id" => author.ap_id <> "/posts/target",
          "type" => "Note",
          "actor" => author.ap_id,
          "content" => "Target",
          "to" => [public()],
          "cc" => [],
          "quotesCount" => if(state == "accepted", do: 1, else: 0)
        }
      )

    quote =
      insert(:note,
        user: quoter,
        data: %{
          "id" => quoter.ap_id <> "/posts/quote",
          "type" => "Note",
          "actor" => quoter.ap_id,
          "content" => "Quote",
          "to" => [public()],
          "cc" => [],
          "quoteUrl" => target.data["id"],
          "quoteState" => state
        }
      )

    stamp =
      if author.local,
        do: QuoteAuthorization.authorization_uri(quote),
        else: author.ap_id <> "/grants/one"

    record =
      Repo.insert!(
        QuoteAuthorization.changeset(%QuoteAuthorization{}, %{
          quote_object_id: quote.id,
          quoted_object_id: target.id,
          quote_actor: quoter.ap_id,
          quoted_actor: author.ap_id,
          authorization_ap_id: if(state == "accepted", do: stamp),
          state: state,
          policy: "public",
          local: quoter.local
        })
      )

    %{author: author, quoter: quoter, target: target, quote: quote, record: record, stamp: stamp}
  end

  defp pending_remote_grant do
    context = fixture(author_local: false, quoter_local: true, state: "pending")
    request = stored_request(context)
    record = set_request(context.record, request)
    Map.merge(context, %{request: request, record: record})
  end

  defp request_data(context) do
    %{
      "id" => context.quoter.ap_id <> "/requests/" <> Ecto.UUID.generate(),
      "type" => "QuoteRequest",
      "actor" => context.quoter.ap_id,
      "object" => context.target.data["id"],
      "instrument" => context.quote.data["id"],
      "to" => [context.author.ap_id],
      "cc" => []
    }
  end

  defp stored_request(context) do
    Repo.insert!(%Activity{
      actor: context.quoter.ap_id,
      local: context.quoter.local,
      recipients: [context.author.ap_id],
      data: request_data(context)
    })
  end

  defp set_request(record, request) do
    record |> Ecto.Changeset.change(request_ap_id: request.data["id"]) |> Repo.update!()
  end

  defp response_data(context, type) do
    data = %{
      "id" => context.author.ap_id <> "/responses/" <> Ecto.UUID.generate(),
      "type" => type,
      "actor" => context.author.ap_id,
      "object" => context.request.data["id"],
      "to" => [context.quoter.ap_id],
      "cc" => []
    }

    if type == "Accept", do: Map.put(data, "result", context.stamp), else: data
  end

  defp responses(request_id) do
    Repo.all(
      from(activity in Activity,
        where: fragment("?->>'object' = ?", activity.data, ^request_id),
        select: fragment("?->>'type'", activity.data)
      )
    )
  end

  defp document(context) do
    %{
      "id" => context.stamp,
      "type" => "QuoteAuthorization",
      "attributedTo" => context.author.ap_id,
      "interactingObject" => context.quote.data["id"],
      "interactionTarget" => context.target.data["id"]
    }
  end

  defp assert_revoked(context) do
    record = Repo.get!(QuoteAuthorization, context.record.id)
    assert record.state == "revoked"
    assert is_nil(record.authorization_ap_id)
    quote = Repo.get!(Object, context.quote.id)
    assert quote.data["quoteState"] == "revoked"
    refute Map.has_key?(quote.data, "quoteAuthorization")
    assert Repo.get!(Object, context.target.id).data["quotesCount"] == 0
  end

  defp public, do: Pleroma.Constants.as_public()
end

# end of quote_consent_lifecycle_test.exs
