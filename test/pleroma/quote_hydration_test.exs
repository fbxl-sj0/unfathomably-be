# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: quote_hydration_test.exs
# Purpose: Protect asynchronous quotes, reconciliation and diagnostic privacy.
# Does not contact real peers or create production quote activity.

defmodule Pleroma.QuoteHydrationTest do
  use Pleroma.DataCase
  use Oban.Testing, repo: Pleroma.Repo

  import ExUnit.CaptureLog
  import Pleroma.Factory

  alias Pleroma.QuoteAuthorization
  alias Pleroma.QuoteHydration
  alias Pleroma.Repo
  alias Pleroma.Workers.RemoteFetcherWorker

  test "enqueues a missing quote object for asynchronous hydration" do
    quote_actor = insert(:user)
    quote_url = "https://remote.example/objects/missing-quote"

    quote_object =
      insert(:note,
        user: quote_actor,
        data: %{
          "id" => "https://remote.example/objects/quote",
          "actor" => quote_actor.ap_id,
          "quoteUrl" => quote_url
        }
      )

    assert {:ok, %Oban.Job{}} = QuoteHydration.maybe_enqueue(quote_object, false, 1)

    assert_enqueued(
      worker: RemoteFetcherWorker,
      args: %{"op" => "fetch_quote", "id" => quote_url, "depth" => 1}
    )
  end

  test "a missing quote recovers after an earlier cancelled fetch" do
    target = "https://remote.example/objects/quote-recovery"
    past = DateTime.add(DateTime.utc_now(), -3_600, :second)

    original =
      %{"op" => "fetch_quote", "id" => target, "depth" => 1}
      |> RemoteFetcherWorker.new(unique: false)
      |> Ecto.Changeset.change(state: "cancelled", inserted_at: past, cancelled_at: past)
      |> Repo.insert!()

    assert {:ok, recovered} =
             QuoteHydration.maybe_enqueue(
               %Pleroma.Object{data: %{"quoteUrl" => target}},
               false,
               1
             )

    refute recovered.id == original.id
    assert Repo.get!(Oban.Job, original.id).state == "cancelled"
  end

  test "logs new work without leaking targets or chattering for duplicates" do
    target = "https://private.example/objects/secret?token=credential-sentinel"
    object = %Pleroma.Object{data: %{"quoteUrl" => target}}

    log =
      capture_log([level: :debug], fn ->
        assert {:ok, first} = QuoteHydration.maybe_enqueue(object, false, 1)
        assert {:ok, duplicate} = QuoteHydration.maybe_enqueue(object, false, 2)
        assert first.id == duplicate.id
      end)

    # SQL tracing deliberately includes query parameters at debug level. This
    # checks the new application diagnostic, not the separate Ecto trace.
    diagnostics =
      log
      |> String.split("\n")
      |> Enum.filter(&String.contains?(&1, "Deferred quote hydration"))

    assert [message] = diagnostics
    assert message =~ ~r/Deferred quote hydration queued as job \d+\z/
    refute message =~ "private.example"
    refute message =~ "credential-sentinel"
  end

  test "reconciles quote objects that reference the hydrated object" do
    quoted_actor = insert(:user)
    quote_actor = insert(:user)

    quoted_object =
      insert(:note,
        user: quoted_actor,
        data: %{
          "id" => "https://origin.example/objects/hydrated",
          "actor" => quoted_actor.ap_id
        }
      )

    quote_object =
      insert(:note,
        user: quote_actor,
        data: %{
          "id" => "https://remote.example/objects/quote",
          "actor" => quote_actor.ap_id,
          "quoteUrl" => quoted_object.data["id"]
        }
      )

    assert QuoteAuthorization.get_by_quote_object(quote_object) == nil
    assert QuoteHydration.reconcile(quoted_object.data["id"]) == :ok

    assert %QuoteAuthorization{
             quote_object_id: quote_object_id,
             quoted_object_id: quoted_object_id
           } = QuoteAuthorization.get_by_quote_object(quote_object)

    assert quote_object_id == quote_object.id
    assert quoted_object_id == quoted_object.id
  end
end

# end of quote_hydration_test.exs
