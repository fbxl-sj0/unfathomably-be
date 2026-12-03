# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.QuoteAuthorizationUpdateWorkerTest do
  use Pleroma.DataCase
  use Oban.Testing, repo: Pleroma.Repo
  require Pleroma.Constants

  import Pleroma.Factory
  import Ecto.Query
  import Mock

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.QuoteAuthorization
  alias Pleroma.Repo
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.Streamer
  alias Pleroma.Workers.QuoteAuthorizationUpdateWorker

  test "accepting a pending local quote queues its federated Update" do
    quoted_actor = insert(:user)
    quote_actor = insert(:user)

    quoted_object =
      insert(:note,
        user: quoted_actor,
        data: %{
          "id" => "https://local.example/objects/quoted-for-approval",
          "type" => "Note",
          "actor" => quoted_actor.ap_id,
          "to" => [Pleroma.Constants.as_public()]
        }
      )

    quote_object =
      insert(:note,
        user: quote_actor,
        data: %{
          "id" => "https://local.example/objects/quote-awaiting-approval",
          "type" => "Note",
          "actor" => quote_actor.ap_id,
          "quoteUrl" => quoted_object.data["id"],
          "to" => [Pleroma.Constants.as_public()],
          "cc" => []
        }
      )

    record =
      Repo.insert!(
        QuoteAuthorization.changeset(%QuoteAuthorization{}, %{
          quote_object_id: quote_object.id,
          quoted_object_id: quoted_object.id,
          quote_actor: quote_actor.ap_id,
          quoted_actor: quoted_actor.ap_id,
          state: "pending",
          policy: "manual",
          local: true
        })
      )

    authorization = QuoteAuthorization.authorization_uri(quote_object)

    assert {:ok, %Object{data: %{"quoteAuthorization" => ^authorization}}} =
             QuoteAuthorization.transition(record, "accepted", authorization)

    assert_enqueued(
      worker: QuoteAuthorizationUpdateWorker,
      args: %{
        "quote_object_id" => quote_object.id,
        "authorization" => authorization
      }
    )
  end

  test "withdrawal publishes an Update without the stamp, not a Delete of the quote" do
    {author, quoter, quote, record} = accepted_quote()
    approval = queued_job("authorization")

    assert {:ok, _} = QuoteAuthorization.reject(quote, author)
    withdrawal = queued_job("withdrawn_state")
    assert withdrawal.args["withdrawn_state"] == "revoked"
    assert :discard = QuoteAuthorizationUpdateWorker.perform(approval)
    assert :ok = QuoteAuthorizationUpdateWorker.perform(withdrawal)

    [update] = quote_updates(quoter)
    assert update.data["object"]["id"] == quote.object.data["id"]
    refute Map.has_key?(update.data["object"], "quoteAuthorization")
    assert update.actor == quoter.ap_id

    refute Repo.exists?(
             from(a in Activity,
               where:
                 a.actor == ^quoter.ap_id and
                   fragment("?->>'type' = 'Delete'", a.data)
             )
           )

    assert QuoteAuthorization.get_by_quote_object(record.quote_object_id).state == "revoked"
  end

  test "rejecting a previously accepted local grant also publishes its removal" do
    {_author, quoter, _quote, record} = accepted_quote()
    assert {:ok, _} = QuoteAuthorization.transition(record, "rejected")
    assert :ok = QuoteAuthorizationUpdateWorker.perform(queued_job("withdrawn_state"))
    [update] = quote_updates(quoter)
    refute Map.has_key?(update.data["object"], "quoteAuthorization")
  end

  test "the existing approval job still publishes a retained stamp" do
    {_author, quoter, _quote, record} = accepted_quote()
    original = Repo.get!(Object, record.quote_object_id).data
    job = queued_job("authorization")
    assert :ok = QuoteAuthorizationUpdateWorker.perform(job)
    [update] = quote_updates(quoter)
    assert update.data["object"]["quoteAuthorization"] == record.authorization_ap_id
    assert {:ok, _publication, 0} = DateTime.from_iso8601(update.data["published"])
    assert {:ok, _revision, 0} = DateTime.from_iso8601(update.data["updated"])
    assert update.data["published"] == update.data["updated"]

    # Authorization handoff uses a durable publication revision, but must not
    # rewrite the locally stored content's original publication/edit history.
    current = Repo.get!(Object, record.quote_object_id).data
    assert current["published"] == original["published"]
    assert current["updated"] == original["updated"]

    assert :ok = QuoteAuthorizationUpdateWorker.perform(job)
    assert [^update] = quote_updates(quoter)
  end

  test "stale withdrawal state cannot publish against a newer grant" do
    {_author, quoter, _quote, record} = accepted_quote()

    job = %Oban.Job{
      args: %{"quote_object_id" => record.quote_object_id, "withdrawn_state" => "revoked"},
      inserted_at: DateTime.utc_now()
    }

    assert :discard = QuoteAuthorizationUpdateWorker.perform(job)
    assert quote_updates(quoter) == []
  end

  test "an explicit quote-removal edit does not queue another Update" do
    {_author, _quoter, quote, record} = accepted_quote()
    object = Repo.get!(Object, record.quote_object_id)

    {:ok, _} =
      Object.update_and_set_cache(
        Object.change(
          object,
          %{data: Map.delete(object.data, "quoteUrl")}
        )
      )

    assert :ok = QuoteAuthorization.reconcile_withdrawn_quote(quote.object, %{"quoteUrl" => nil})

    refute_enqueued(
      worker: QuoteAuthorizationUpdateWorker,
      args: %{"quote_object_id" => record.quote_object_id, "withdrawn_state" => "revoked"}
    )
  end

  test "a newer stored edit supersedes the queued withdrawal" do
    {author, quoter, quote, record} = accepted_quote()
    assert {:ok, _} = QuoteAuthorization.reject(quote, author)
    job = queued_job("withdrawn_state")
    object = Repo.get!(Object, record.quote_object_id)
    edited_at = DateTime.add(job.inserted_at, 2, :second) |> DateTime.to_iso8601()

    {:ok, _} =
      Object.update_and_set_cache(
        Object.change(
          object,
          %{data: Map.put(object.data, "updated", edited_at)}
        )
      )

    assert :ok = QuoteAuthorizationUpdateWorker.perform(job)
    assert quote_updates(quoter) == []
  end

  test "withdrawal handoff failure rolls back the grant and its stamp" do
    {_author, _quoter, _quote, record} = accepted_quote()

    with_mock QuoteAuthorizationUpdateWorker, [:passthrough],
      enqueue_withdrawal: fn _, _ -> {:error, :handoff_unavailable} end do
      assert {:error, {:quote_update_enqueue_failed, :handoff_unavailable}} =
               QuoteAuthorization.transition(record, "revoked")
    end

    current = QuoteAuthorization.get_by_quote_object(record.quote_object_id)
    assert current.state == "accepted"
    assert current.authorization_ap_id == record.authorization_ap_id

    assert Repo.get!(Object, record.quote_object_id).data["quoteAuthorization"] ==
             record.authorization_ap_id
  end

  test "a mismatched quote actor cannot publish a withdrawal" do
    {author, quoter, quote, record} = accepted_quote()
    assert {:ok, _} = QuoteAuthorization.reject(quote, author)
    object = Repo.get!(Object, record.quote_object_id)

    {:ok, _} =
      Object.update_and_set_cache(
        Object.change(
          object,
          %{data: Map.put(object.data, "actor", author.ap_id)}
        )
      )

    assert :discard = QuoteAuthorizationUpdateWorker.perform(queued_job("withdrawn_state"))
    assert quote_updates(quoter) == []
  end

  test "withdrawal has one real Update stream event and no preceding synthetic Update" do
    {author, quoter, quote, _record} = accepted_quote()
    actor = quoter.ap_id
    receiver = self()

    # Both paths reach this broker boundary. Mocking ActivityPub.stream_out
    # misses its module-internal calls from notify_and_stream.
    with_mock Streamer, [:passthrough],
      stream: fn _topics, item ->
        if match?(%Activity{}, item), do: send(receiver, {:quote_stream, item.data})
        :ok
      end do
      assert {:ok, _} = QuoteAuthorization.reject(quote, author)
      refute_received {:quote_stream, %{"type" => "Update", "actor" => ^actor}}
      assert :ok = QuoteAuthorizationUpdateWorker.perform(queued_job("withdrawn_state"))
      assert_received {:quote_stream, %{"type" => "Update", "actor" => ^actor}}
      refute_received {:quote_stream, %{"type" => "Update", "actor" => ^actor}}
    end
  end

  defp accepted_quote do
    author = insert(:user)
    quoter = insert(:user)

    {:ok, target} =
      CommonAPI.post(author, %{status: "Quoted post", quote_approval_policy: "manual"})

    {:ok, quote} = CommonAPI.post(quoter, %{status: "Quoting post", quote_id: target.id})
    assert {:ok, quote} = QuoteAuthorization.approve(quote, author)
    record = QuoteAuthorization.get_by_quote_object(quote.object)
    assert record.local and record.state == "accepted"
    {author, quoter, quote, record}
  end

  defp queued_job(key) do
    jobs =
      all_enqueued(worker: QuoteAuthorizationUpdateWorker)
      |> Enum.filter(fn job -> Map.has_key?(job.args, key) end)

    assert [job] = jobs
    job
  end

  defp quote_updates(quoter) do
    Repo.all(
      from(a in Activity,
        where:
          a.actor == ^quoter.ap_id and
            fragment("?->>'type' = 'Update'", a.data)
      )
    )
  end
end

# end of quote_authorization_update_worker_test.exs
