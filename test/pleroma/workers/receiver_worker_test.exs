# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: receiver_worker_test.exs
# Purpose: Guard incoming federation retry and terminal-error behavior.
# Responsibilities: Exercise bounded retries without contacting remote peers.
# This file intentionally does not perform live federation requests.

defmodule Pleroma.Workers.ReceiverWorkerTest do
  use Pleroma.DataCase, async: false
  use Oban.Testing, repo: Pleroma.Repo

  import Mock
  import Pleroma.Factory

  alias Pleroma.Workers.ReceiverWorker

  setup do
    clear_config([:instance, :federating], true)
  end

  test "it does not retry malformed incoming params" do
    assert {:cancel, :missing_incoming_ap_doc_params} =
             ReceiverWorker.perform(%Oban.Job{
               args: %{"op" => "incoming_ap_doc", "params" => ["not", "a", "map"]}
             })

    assert {:cancel, :missing_incoming_ap_doc_params} =
             ReceiverWorker.perform(%Oban.Job{
               args: %{"op" => "unknown"}
             })
  end

  test "it processes verified incoming jobs that preserve request headers normally" do
    params = insert(:note_activity).data

    with_mock Pleroma.Web.Federator,
      perform: fn :incoming_ap_doc, received_params ->
        assert received_params == params
        {:ok, :accepted}
      end do
      assert {:ok, :accepted} =
               ReceiverWorker.perform(%Oban.Job{
                 args: %{
                   "op" => "incoming_ap_doc",
                   "params" => params,
                   "req_headers" => [["signature", "verified"]]
                 }
               })
    end
  end

  test "it does not retry MRF reject" do
    actor = insert(:user, local: false)
    params = insert(:note, user: actor, data: %{"id" => actor.ap_id <> "/statuses/1"}).data

    with_mock Pleroma.Web.ActivityPub.Transmogrifier,
      handle_incoming: fn _, _ -> {:reject, "MRF"} end do
      assert {:cancel, "MRF"} =
               ReceiverWorker.perform(%Oban.Job{
                 args: %{"op" => "incoming_ap_doc", "params" => params}
               })
    end
  end

  test "it does not retry ObjectValidator reject" do
    actor = insert(:user, local: false)

    params =
      insert(:note_activity, user: actor, local: false).data
      |> Map.put("id", actor.ap_id <> "/activities/1")
      |> Map.put("object", %{
        "type" => "Note",
        "id" => actor.ap_id <> "/statuses/1"
      })

    with_mock Pleroma.Web.ActivityPub.ObjectValidator, [:passthrough],
      validate: fn _, _ -> {:error, %Ecto.Changeset{}} end do
      assert {:cancel, {:error, %Ecto.Changeset{}}} =
               ReceiverWorker.perform(%Oban.Job{
                 args: %{"op" => "incoming_ap_doc", "params" => params}
               })
    end
  end

  test "it completes duplicate deliveries idempotently" do
    actor = insert(:user, local: false)

    params =
      insert(:note_activity,
        user: actor,
        local: false,
        data_attrs: %{"id" => actor.ap_id <> "/activities/1"}
      ).data

    assert {:ok, :already_present} =
             ReceiverWorker.perform(%Oban.Job{
               args: %{"op" => "incoming_ap_doc", "params" => params}
             })
  end

  test "it completes duplicate Like validation idempotently" do
    params = insert(:note_activity).data

    changeset =
      {%{}, %{actor: :string, object: :string}}
      |> Ecto.Changeset.change()
      |> Ecto.Changeset.add_error(:actor, "already liked this object")
      |> Ecto.Changeset.add_error(:object, "already liked by this actor")

    with_mock Pleroma.Web.Federator,
      perform: fn :incoming_ap_doc, _ -> {:error, {:validate, {:error, changeset}}} end do
      assert {:ok, :already_present} =
               ReceiverWorker.perform(%Oban.Job{
                 args: %{"op" => "incoming_ap_doc", "params" => params}
               })
    end
  end

  test "it does not retry terminal HTTP errors" do
    params = insert(:note_activity).data

    for status <- [400, 405, 406, 421, 501] do
      with_mock Pleroma.Web.Federator,
        perform: fn :incoming_ap_doc, _ -> {:error, {:http, status}} end do
        assert {:cancel, {:http, ^status}} =
                 ReceiverWorker.perform(%Oban.Job{
                   args: %{"op" => "incoming_ap_doc", "params" => params}
                 })
      end
    end
  end

  test "it bounds retries for unavailable remote action targets" do
    params = insert(:note_activity).data

    with_mock Pleroma.Web.Federator,
      perform: fn :incoming_ap_doc, _ -> {:error, :remote_object_unavailable} end do
      assert {:error, :remote_object_unavailable} =
               ReceiverWorker.perform(%Oban.Job{
                 attempt: 2,
                 args: %{"op" => "incoming_ap_doc", "params" => params}
               })

      assert {:cancel, {:remote_object_retries_exhausted, {:error, :remote_object_unavailable}}} =
               ReceiverWorker.perform(%Oban.Job{
                 attempt: 3,
                 args: %{"op" => "incoming_ap_doc", "params" => params}
               })
    end
  end

  test "it retries an Announce quickly while its referenced Create is pending" do
    object_id = "https://peertube.example/videos/watch/queued"

    create = %{
      "id" => "https://peertube.example/activities/create-queued",
      "type" => "Create",
      "actor" => "https://peertube.example/accounts/channel",
      "object" => %{"id" => object_id, "type" => "Video"}
    }

    assert {:ok, _job} =
             %{"op" => "incoming_ap_doc", "params" => create}
             |> ReceiverWorker.new()
             |> Oban.insert()

    announce_job = %Oban.Job{
      attempt: 2,
      args: %{
        "op" => "incoming_ap_doc",
        "params" => %{
          "type" => "Announce",
          "actor" => "https://peertube.example/accounts/channel",
          "object" => object_id
        }
      }
    }

    assert ReceiverWorker.backoff(announce_job) == 10
  end

  test "it keeps the normal backoff when an Announce has no pending Create" do
    job = %Oban.Job{
      attempt: 1,
      args: %{
        "op" => "incoming_ap_doc",
        "params" => %{"type" => "Announce", "object" => "https://remote.example/missing"}
      }
    }

    assert ReceiverWorker.backoff(job) >= 5 * 60
  end

  test "it retries a fresh same-origin Announce object miss only twice" do
    received_at = DateTime.utc_now()

    published =
      received_at
      |> DateTime.add(-1, :second)
      |> DateTime.to_iso8601()

    params = %{
      "type" => "Announce",
      "actor" => "https://remote.example/users/booster",
      "object" => "https://remote.example/users/author/statuses/new",
      "published" => published
    }

    for error <- [{:error, :not_found}, {:error, {:http, 404}}] do
      with_mock Pleroma.Web.Federator,
        perform: fn :incoming_ap_doc, _ -> error end do
        for attempt <- [1, 2] do
          assert {:error, :remote_object_unavailable} =
                   ReceiverWorker.perform(%Oban.Job{
                     attempt: attempt,
                     inserted_at: received_at,
                     args: %{"op" => "incoming_ap_doc", "params" => params}
                   })
        end

        terminal_reason = if error == {:error, {:http, 404}}, do: {:http, 404}, else: error

        assert {:cancel, ^terminal_reason} =
                 ReceiverWorker.perform(%Oban.Job{
                   attempt: 3,
                   inserted_at: received_at,
                   args: %{"op" => "incoming_ap_doc", "params" => params}
                 })
      end
    end
  end

  test "it keeps unrelated and old Announce object misses terminal" do
    received_at = DateTime.utc_now()

    fresh_published =
      received_at
      |> DateTime.to_iso8601()

    old_published =
      received_at
      |> DateTime.add(-11 * 60, :second)
      |> DateTime.to_iso8601()

    params = %{
      "type" => "Announce",
      "actor" => "https://remote.example/users/booster",
      "object" => "https://remote.example/users/author/statuses/new",
      "published" => fresh_published
    }

    terminal_params = [
      Map.put(params, "published", old_published),
      Map.delete(params, "published"),
      Map.put(params, "object", "https://other.example/statuses/new"),
      Map.put(params, "object", "not-a-url"),
      Map.put(params, "type", "Create")
    ]

    with_mock Pleroma.Web.Federator,
      perform: fn :incoming_ap_doc, _ -> {:error, :not_found} end do
      for terminal <- terminal_params do
        assert {:cancel, {:error, :not_found}} =
                 ReceiverWorker.perform(%Oban.Job{
                   attempt: 1,
                   inserted_at: received_at,
                   args: %{"op" => "incoming_ap_doc", "params" => terminal}
                 })
      end
    end
  end

  test "it bounds retries after verified TLS compatibility also fails" do
    params = insert(:note_activity).data

    error = {:error, {:tls_alert, {:handshake_failure, ~c"TLS client: handshake failed"}}}

    with_mock Pleroma.Web.Federator,
      perform: fn :incoming_ap_doc, _ -> error end do
      assert ^error =
               ReceiverWorker.perform(%Oban.Job{
                 attempt: 2,
                 args: %{"op" => "incoming_ap_doc", "params" => params}
               })

      assert {:cancel, {:transport_retries_exhausted, ^error}} =
               ReceiverWorker.perform(%Oban.Job{
                 attempt: 3,
                 args: %{"op" => "incoming_ap_doc", "params" => params}
               })
    end
  end

  test "it cancels incoming federation jobs for PostgreSQL class-22 data errors" do
    params = insert(:note_activity).data

    error =
      Postgrex.Error.exception(
        message: "invalid text representation",
        postgres: %{
          code: "22P02",
          severity: "ERROR",
          message: "invalid text representation"
        }
      )

    with_mock Pleroma.Web.Federator,
      perform: fn :incoming_ap_doc, _ -> {:error, {:side_effects, error}} end do
      assert {:cancel, {:terminal_database_data_error, "22P02"}} =
               ReceiverWorker.perform(%Oban.Job{
                 args: %{"op" => "incoming_ap_doc", "params" => params}
               })
    end
  end

  test "it re-raises PostgreSQL errors outside the data-error SQLSTATE class" do
    params = insert(:note_activity).data

    error =
      Postgrex.Error.exception(
        message: "unique constraint violation",
        postgres: %{
          code: "23505",
          severity: "ERROR",
          message: "unique constraint violation"
        }
      )

    with_mock Pleroma.Web.Federator,
      perform: fn :incoming_ap_doc, _ -> raise error end do
      assert_raise Postgrex.Error, fn ->
        ReceiverWorker.perform(%Oban.Job{
          args: %{"op" => "incoming_ap_doc", "params" => params}
        })
      end
    end
  end
end

# end of receiver_worker_test.exs
