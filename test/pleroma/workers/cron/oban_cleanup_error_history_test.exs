# Project: Unfathomably BE
# File: oban_cleanup_error_history_test.exs
# Purpose: Keep janitor heuristics from consuming valid infrastructure retries.
# Responsibilities: Latest-error ownership and bounded database preservation.
# Does not run maintenance DDL or contact production or remote peers.

defmodule Pleroma.Workers.Cron.ObanCleanupErrorHistoryTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Repo
  alias Pleroma.Workers.Cron.ObanCleanupWorker
  alias Pleroma.Workers.PublisherWorker
  alias Pleroma.Workers.ReceiverWorker
  alias Pleroma.Workers.RemoteFetcherWorker

  test "an old transport timeout does not describe the current database failure" do
    job =
      insert_job(
        ReceiverWorker,
        ["{:error, :timeout}", "** (DBConnection.ConnectionError) checkout timeout"],
        3
      )

    assert 0 = ObanCleanupWorker.discard_exhausted_receiver_transport_retries()
    assert %Oban.Job{state: "retryable"} = Repo.get!(Oban.Job, job.id)
  end

  test "an old terminal HTTP error cannot discard a later transient reply" do
    job = insert_job(ReceiverWorker, ["{:error, {:http, 404}}", "{:error, {:http, 503}}"], 3)
    assert 0 = ObanCleanupWorker.discard_fixed_federation_exception_retries()
    assert %Oban.Job{state: "retryable"} = Repo.get!(Oban.Job, job.id)
  end

  test "current database errors are preserved even when query text mentions terminal HTTP" do
    job = insert_job(ReceiverWorker, ["%Postgrex.Error{message: http 404 timeout}"], 3)
    assert 0 = ObanCleanupWorker.discard_fixed_federation_exception_retries()
    assert 0 = ObanCleanupWorker.discard_exhausted_receiver_transport_retries()
    assert %Oban.Job{state: "retryable"} = Repo.get!(Oban.Job, job.id)
  end

  test "a current exhausted transport error remains eligible for cleanup" do
    job =
      insert_job(
        ReceiverWorker,
        ["** (DBConnection.ConnectionError) unavailable", "{:error, :timeout}"],
        3
      )

    assert 1 = ObanCleanupWorker.discard_exhausted_receiver_transport_retries()
    assert %Oban.Job{state: "discarded"} = Repo.get!(Oban.Job, job.id)
  end

  test "a current terminal HTTP error remains eligible for cleanup" do
    job = insert_job(ReceiverWorker, ["{:error, {:http, 503}}", "{:error, {:http, 404}}"], 3)
    assert 1 = ObanCleanupWorker.discard_fixed_federation_exception_retries()
    assert %Oban.Job{state: "discarded"} = Repo.get!(Oban.Job, job.id)
  end

  test "publisher cleanup uses the latest attempt rather than a stale terminal status" do
    job = insert_job(PublisherWorker, ["status: 404", "status: 503"], 3)
    assert 0 = ObanCleanupWorker.discard_terminal_publisher_retries()
    assert %Oban.Job{state: "retryable"} = Repo.get!(Oban.Job, job.id)
  end

  test "publisher server errors remain retryable through the bounded outbound budget" do
    job = insert_job(PublisherWorker, ["{:error, {:http, 503}}"], 20, 21)

    assert 0 = ObanCleanupWorker.discard_terminal_publisher_retries()
    assert %Oban.Job{state: "retryable"} = Repo.get!(Oban.Job, job.id)

    Repo.update!(Ecto.Changeset.change(job, attempt: 21))

    assert 1 = ObanCleanupWorker.discard_terminal_publisher_retries()
    assert %Oban.Job{state: "discarded"} = Repo.get!(Oban.Job, job.id)
  end

  test "remote fetch cleanup preserves a later database exception" do
    job =
      insert_job(
        RemoteFetcherWorker,
        ["{:error, {:http, 404}}", "** (Postgrex.Error) ERROR 40001 serialization failure"],
        3
      )

    assert 0 = ObanCleanupWorker.discard_fixed_federation_exception_retries()
    assert %Oban.Job{state: "retryable"} = Repo.get!(Oban.Job, job.id)
  end

  test "an HTTP URL containing status digits is not a publisher HTTP response" do
    job = insert_job(PublisherWorker, ["timeout fetching https://peer.example/503"], 21, 21)
    assert 0 = ObanCleanupWorker.discard_terminal_publisher_retries()
    assert %Oban.Job{state: "retryable"} = Repo.get!(Oban.Job, job.id)
  end

  test "an empty error history does not create a terminal diagnosis" do
    job = insert_job(ReceiverWorker, [], 3)
    assert 0 = ObanCleanupWorker.discard_fixed_federation_exception_retries()
    assert 0 = ObanCleanupWorker.discard_exhausted_receiver_transport_retries()
    assert %Oban.Job{state: "retryable"} = Repo.get!(Oban.Job, job.id)
  end

  defp insert_job(worker, errors, attempt, max_attempts \\ 5) do
    worker.new(%{"op" => "incoming_ap_doc", "activity_key" => Ecto.UUID.generate()},
      max_attempts: max_attempts
    )
    |> Ecto.Changeset.change(
      state: "retryable",
      attempt: attempt,
      errors:
        Enum.with_index(errors, 1)
        |> Enum.map(fn {error, index} ->
          %{"error" => error, "attempt" => index, "at" => DateTime.to_iso8601(DateTime.utc_now())}
        end)
    )
    |> Repo.insert!()
  end
end

# end of oban_cleanup_error_history_test.exs
