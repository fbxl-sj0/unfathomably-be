# Unfathomably BE
# File: remote_fetcher_worker_test.exs
# Purpose: Qualify remote hydration result and retry contracts.
# Responsibilities: Private mocks, terminal outcomes and bounded recovery.
# Does not contact live peers or alter production queues.

# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.RemoteFetcherWorkerTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory
  import Tesla.Mock

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Object.Fetcher
  alias Pleroma.Web.ActivityPub.RemoteReplies
  alias Pleroma.Workers.RemoteFetcherWorker

  require Pleroma.Constants

  setup do: clear_config([:instance, :federating], true)

  test "uses a configurable worker timeout" do
    assert RemoteFetcherWorker.timeout(%Oban.Job{}) == 30_000

    clear_config([RemoteFetcherWorker, :timeout_ms], 45_000)
    assert RemoteFetcherWorker.timeout(%Oban.Job{}) == 45_000

    clear_config([RemoteFetcherWorker, :timeout_ms], 100)
    assert RemoteFetcherWorker.timeout(%Oban.Job{}) == 1_000
  end

  test "deduplicates incomplete fetches by target and mode" do
    args = %{"id" => "https://remote.example/objects/1", "depth" => 1}

    assert {:ok, first_job} = RemoteFetcherWorker.enqueue("fetch_remote", args)
    assert {:ok, duplicate_job} = RemoteFetcherWorker.enqueue("fetch_remote", args)

    assert first_job.id == duplicate_job.id
    assert duplicate_job.conflict?

    assert {:ok, thread_job} =
             RemoteFetcherWorker.enqueue("fetch_remote", Map.put(args, "thread", true))

    refute thread_job.id == first_job.id
  end

  test "cancels malformed remote fetch ids instead of retrying them" do
    assert {:cancel, :bad_request} =
             RemoteFetcherWorker.perform(%Oban.Job{
               args: %{
                 "op" => "fetch_remote",
                 "id" => %{"bad" => "shape"}
               }
             })

    assert {:cancel, :bad_request} =
             RemoteFetcherWorker.perform(%Oban.Job{
               args: %{"op" => "fetch_remote", "id" => ""}
             })

    assert {:cancel, :bad_request} =
             RemoteFetcherWorker.perform(%Oban.Job{
               args: %{"op" => "fetch_remote"}
             })

    assert {:cancel, :bad_request} =
             RemoteFetcherWorker.perform(%Oban.Job{
               args: %{"op" => "unknown"}
             })
  end

  test "cancels permanent remote fetch failures" do
    with_mock Fetcher, fetch_object_from_id: fn _, _ -> {:error, {:http, 404}} end do
      assert {:cancel, :not_found} =
               RemoteFetcherWorker.perform(%Oban.Job{
                 args: %{"op" => "fetch_remote", "id" => "https://remote.example/missing"}
               })
    end
  end

  test "cancels dormant-host fetches instead of retrying them" do
    with_mock Fetcher, fetch_object_from_id: fn _, _ -> {:error, :unreachable_host} end do
      assert {:cancel, :unreachable_host} =
               RemoteFetcherWorker.perform(%Oban.Job{
                 args: %{
                   "op" => "fetch_remote",
                   "id" => "https://dormant.example/objects/1"
                 }
               })
    end
  end

  test "cancels private-network fetches instead of retrying SSRF rejections" do
    with_mock Fetcher, fetch_object_from_id: fn _, _ -> {:error, :private_network_address} end do
      assert {:cancel, :private_network_address} =
               RemoteFetcherWorker.perform(%Oban.Job{
                 args: %{
                   "op" => "fetch_remote",
                   "id" => "https://private-address.example/objects/1"
                 }
               })
    end
  end

  test "retries recoverable DNS failures only within the bounded attempt window" do
    with_mock Fetcher, fetch_object_from_id: fn _, _ -> {:error, :unresolvable_address} end do
      job = %Oban.Job{
        attempt: 1,
        max_attempts: 3,
        args: %{
          "op" => "fetch_remote",
          "id" => "https://gone.invalid/objects/1"
        }
      }

      assert {:error, :unresolvable_address} = RemoteFetcherWorker.perform(job)

      assert {:cancel, {:transport_retries_exhausted, :unresolvable_address}} =
               RemoteFetcherWorker.perform(%{job | attempt: 3})
    end
  end

  test "cancels remote objects with JSONB-unsafe values instead of retrying them" do
    with_mock Fetcher, fetch_object_from_id: fn _, _ -> {:error, :invalid_json_value} end do
      assert {:cancel, :invalid_json_value} =
               RemoteFetcherWorker.perform(%Oban.Job{
                 args: %{
                   "op" => "fetch_remote",
                   "id" => "https://remote.example/objects/nul-content"
                 }
               })
    end
  end

  test "cancels terminal remote fetch HTTP failures instead of retrying forever" do
    terminal_responses = [
      {400, :bad_request},
      {405, :method_not_allowed},
      {406, :not_acceptable},
      {421, :misdirected_request},
      {501, :not_implemented}
    ]

    Enum.each(terminal_responses, fn {status, reason} ->
      with_mock Fetcher, fetch_object_from_id: fn _, _ -> {:error, {:http, status}} end do
        assert {:cancel, ^reason} =
                 RemoteFetcherWorker.perform(%Oban.Job{
                   args: %{
                     "op" => "fetch_remote",
                     "id" => "https://remote.example/terminal/#{status}"
                   }
                 })
      end
    end)
  end

  test "cancels reaction activities whose actor or object cannot be fetched" do
    with_mock Fetcher,
      fetch_object_from_id: fn _, _ ->
        {:error, {:transmogrifier, {:error, :object_not_found}}}
      end do
      assert {:cancel, :object_not_found} =
               RemoteFetcherWorker.perform(%Oban.Job{
                 args: %{
                   "op" => "fetch_remote",
                   "id" => "https://remote.example/activities/like/1"
                 }
               })
    end
  end

  test "cancels fetches whose validated author is deactivated" do
    actor = insert(:user, local: false, is_active: false)

    changeset =
      {%{}, %{actor: :string}}
      |> Ecto.Changeset.change(actor: actor.ap_id)
      |> Ecto.Changeset.add_error(:actor, "user is deactivated")

    result =
      {:error, {:transmogrifier, {:error, {:validate, {:error, changeset}}}}}

    with_mock Fetcher, fetch_object_from_id: fn _, _ -> result end do
      assert {:cancel, {:remote_actor_deactivated, actor_id}} =
               RemoteFetcherWorker.perform(%Oban.Job{
                 args: %{
                   "op" => "fetch_remote",
                   "id" => "https://remote.example/objects/deactivated-author"
                 }
               })

      assert actor_id == actor.ap_id
    end
  end

  test "cancels deterministic remote object validation failures" do
    changeset =
      {%{}, %{name: :string}}
      |> Ecto.Changeset.change()
      |> Ecto.Changeset.add_error(:name, "can't be blank", validation: :required)

    result =
      {:error, {:transmogrifier, {:error, {:validate, {:error, changeset}}}}}

    with_mock Fetcher, fetch_object_from_id: fn _, _ -> result end do
      assert {:cancel, :remote_object_validation_failed} =
               RemoteFetcherWorker.perform(%Oban.Job{
                 args: %{
                   "op" => "fetch_remote",
                   "id" => "https://remote.example/objects/invalid-poll"
                 }
               })
    end
  end

  test "accepts a duplicate-object validation race when the requested object now exists" do
    object = insert(:note)

    changeset =
      {%{}, %{object: :string}}
      |> Ecto.Changeset.change()
      |> Ecto.Changeset.add_error(:object, "The object to create already exists")

    result =
      {:error, {:transmogrifier, {:error, {:validate, {:error, changeset}}}}}

    with_mock Fetcher, fetch_object_from_id: fn _, _ -> result end do
      assert :ok =
               RemoteFetcherWorker.perform(%Oban.Job{
                 args: %{"op" => "fetch_remote", "id" => object.data["id"]}
               })
    end
  end

  test "uses the thread resolver for thread-aware fetch jobs" do
    with_mock RemoteReplies,
      fetch_thread_from_reply: fn id, opts ->
        assert id == "https://remote.example/objects/reply"
        assert opts == [depth: 2]
        {:ok, %Object{}}
      end do
      assert :ok =
               RemoteFetcherWorker.perform(%Oban.Job{
                 args: %{
                   "op" => "fetch_remote",
                   "id" => "https://remote.example/objects/reply",
                   "depth" => 2,
                   "thread" => true
                 }
               })
    end
  end

  test "thread-aware fetch jobs import missing reply ancestors before the leaf" do
    actor = "https://remote.example/users/alice"
    root_id = "https://remote.example/objects/root"
    parent_id = "https://remote.example/objects/reply-parent"
    leaf_id = "https://remote.example/objects/reply-leaf"
    context = "https://remote.example/contexts/thread"
    public = Pleroma.Constants.as_public()

    user =
      insert(:user,
        local: false,
        ap_id: actor,
        follower_address: actor <> "/followers",
        domain: "remote.example"
      )

    root =
      insert(:note,
        user: user,
        data: %{
          "id" => root_id,
          "context" => context,
          "content" => "Root post",
          "to" => [public],
          "cc" => []
        }
      )

    insert(:note_activity,
      local: false,
      user: user,
      note: root,
      data_attrs: %{"context" => context}
    )

    mock(fn
      %{method: :get, url: ^leaf_id} ->
        activitypub_json(%{
          "@context" => "https://www.w3.org/ns/activitystreams",
          "id" => leaf_id,
          "type" => "Note",
          "actor" => actor,
          "attributedTo" => actor,
          "content" => "Leaf reply",
          "context" => context,
          "inReplyTo" => parent_id,
          "to" => [public],
          "cc" => []
        })

      %{method: :get, url: ^parent_id} ->
        activitypub_json(%{
          "@context" => "https://www.w3.org/ns/activitystreams",
          "id" => parent_id,
          "type" => "Note",
          "actor" => actor,
          "attributedTo" => actor,
          "content" => "Parent reply",
          "context" => context,
          "inReplyTo" => root_id,
          "to" => [public],
          "cc" => []
        })
    end)

    assert :ok =
             RemoteFetcherWorker.perform(%Oban.Job{
               args: %{
                 "op" => "fetch_remote",
                 "id" => leaf_id,
                 "depth" => 1,
                 "thread" => true
               }
             })

    assert %Activity{} = Activity.get_create_by_object_ap_id(parent_id)
    assert %Activity{} = Activity.get_create_by_object_ap_id(leaf_id)

    assert %Object{data: %{"inReplyTo" => ^root_id}} = Object.get_by_ap_id(parent_id)
    assert %Object{data: %{"inReplyTo" => ^parent_id}} = Object.get_by_ap_id(leaf_id)
  end

  test "accepts a bare object from a successful thread-aware fetch" do
    job = %Oban.Job{
      args: %{
        "op" => "fetch_remote",
        "id" => "https://remote.example/objects/bare-result",
        "thread" => true,
        "depth" => 2
      }
    }

    with_mock RemoteReplies,
      fetch_thread_from_reply: fn _id, _depth -> %Object{} end do
      assert :ok = RemoteFetcherWorker.perform(job)
    end
  end

  defp activitypub_json(data) do
    %Tesla.Env{
      status: 200,
      headers: HttpRequestMock.activitypub_object_headers(),
      body: Jason.encode!(data)
    }
  end
end

# End of remote_fetcher_worker_test.exs
