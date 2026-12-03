# Pleroma: A lightweight social networking server
# Copyright (C) 2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: quote_revocation_forwarding_test.exs
# Purpose: Exercise durable forwarding of proven public quote-stamp revocations.
# Responsibilities: Preserve original wire authorship and enforce privacy/rollback.
# This file does not prove remote cryptographic verification or private forwarding.

defmodule Pleroma.QuoteRevocationForwardingTest do
  use Pleroma.DataCase
  use Oban.Testing, repo: Pleroma.Repo

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.QuoteAuthorization
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Workers.PublisherWorker

  @public "https://www.w3.org/ns/activitystreams#Public"

  setup do
    clear_config([:instance, :federating], true)
    author = insert(:user, local: false, ap_id: "https://origin.example/users/author")
    quoter = insert(:user)

    follower =
      insert(:user,
        local: false,
        ap_id: "https://follower.example/users/reader",
        inbox: "https://follower.example/inbox",
        shared_inbox: "https://follower.example/inbox"
      )

    assert {:ok, _, _} = User.follow(follower, quoter)
    target = insert(:note, user: author, data: %{"id" => "https://origin.example/posts/target"})
    stamp = "https://origin.example/authorizations/1"

    quote =
      insert(:note,
        user: quoter,
        data: %{
          "quoteUrl" => target.data["id"],
          "quoteAuthorization" => stamp,
          "quoteState" => "accepted",
          "to" => [@public],
          "cc" => []
        }
      )

    create = insert(:note_activity, user: quoter, note: quote)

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
          local: true
        })
      )

    wire = %{
      "id" => "https://origin.example/activities/revoke",
      "type" => "Delete",
      "actor" => author.ap_id,
      "object" => stamp,
      "to" => [@public],
      "cc" => [],
      "signature" => %{
        "type" => "RsaSignature2017",
        "creator" => author.ap_id <> "#main-key",
        "created" => DateTime.to_iso8601(DateTime.utc_now()),
        "signatureValue" => Base.encode64(:crypto.strong_rand_bytes(256))
      }
    }

    %{quote: quote, create: create, record: record, quoter: quoter, wire: wire}
  end

  test "the pipeline queues the original author payload with a local transport signer", context do
    assert {:ok, activity, meta} = Pipeline.common_pipeline(context.wire, local: false)
    assert activity.data["object"] == context.wire["object"]
    refute Keyword.has_key?(meta, :quote_revocation_wire)
    assert [job] = all_enqueued(worker: PublisherWorker)
    assert job.args["params"]["actor_id"] == context.quoter.id
    assert job.args["params"]["inbox"] == "https://follower.example/inbox"
    assert Jason.decode!(job.args["params"]["json"]) == context.wire
    assert Repo.get!(QuoteAuthorization, context.record.id).state == "revoked"
  end

  test "a private quote does not forward to all followers", context do
    context.quote
    |> Ecto.Changeset.change(
      data: Map.put(context.quote.data, "to", [context.quoter.follower_address])
    )
    |> Repo.update!()

    assert {:ok, _, _} = Pipeline.common_pipeline(context.wire, local: false)
    assert all_enqueued(worker: PublisherWorker) == []
  end

  test "a missing proof does not bypass the existing forwarding verifier", context do
    assert {:ok, _, _} =
             Pipeline.common_pipeline(Map.delete(context.wire, "signature"), local: false)

    assert all_enqueued(worker: PublisherWorker) == []
  end

  test "an unpublished quote does not forward", context do
    Repo.delete!(context.create)
    assert {:ok, _, _} = Pipeline.common_pipeline(context.wire, local: false)
    assert all_enqueued(worker: PublisherWorker) == []
  end

  test "forwarding enqueue failure rolls back the activity, grant and quote state", context do
    publisher = Pleroma.Web.Federator.Publisher
    :meck.new(publisher, [:passthrough])

    try do
      :meck.expect(publisher, :enqueue_one, fn _, _, _ -> {:error, :controlled_failure} end)
      assert {:error, _} = Pipeline.common_pipeline(context.wire, local: false)
      assert is_nil(Activity.get_by_ap_id(context.wire["id"]))
      assert Repo.get!(QuoteAuthorization, context.record.id).state == "accepted"

      assert Repo.get!(Object, context.quote.id).data["quoteAuthorization"] ==
               context.wire["object"]
    after
      :meck.unload(publisher)
    end
  end
end

# end of quote_revocation_forwarding_test.exs
