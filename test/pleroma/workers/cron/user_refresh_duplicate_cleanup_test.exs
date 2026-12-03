# Unfathomably BE - user_refresh_duplicate_cleanup_test.exs
# Covers safe janitor repair of historical duplicate remote actor refresh jobs.
# Does not test remote actor fetching or bypass federation validation.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.Cron.UserRefreshDuplicateCleanupTest do
  use Pleroma.DataCase, async: true
  use Oban.Testing, repo: Pleroma.Repo

  alias Pleroma.Repo
  alias Pleroma.Workers.Cron.ObanCleanupWorker
  alias Pleroma.Workers.UserRefreshWorker

  test "cancels redundant retries while preserving the older retry" do
    first =
      UserRefreshWorker.new(%{
        "op" => "refresh",
        "ap_id" => "https://remote.example/users/same"
      })
      |> insert_job()

    duplicate =
      UserRefreshWorker.new(%{
        "op" => "refresh",
        "ap_id" => "https://remote.example/users/other"
      })
      |> insert_job()

    first
    |> Ecto.Changeset.change(state: "retryable")
    |> Repo.update!()

    duplicate
    |> Ecto.Changeset.change(state: "retryable", args: first.args)
    |> Repo.update!()

    assert ObanCleanupWorker.collapse_duplicate_user_refresh_jobs() == 1
    assert Repo.get!(Oban.Job, first.id).state == "retryable"
    assert Repo.get!(Oban.Job, duplicate.id).state == "cancelled"
  end

  test "never cancels an executing refresh" do
    retrying =
      UserRefreshWorker.new(%{
        "op" => "refresh",
        "ap_id" => "https://remote.example/users/same"
      })
      |> insert_job()

    executing =
      UserRefreshWorker.new(%{
        "op" => "refresh",
        "ap_id" => "https://remote.example/users/other"
      })
      |> insert_job()

    retrying
    |> Ecto.Changeset.change(state: "retryable")
    |> Repo.update!()

    executing
    |> Ecto.Changeset.change(state: "executing", args: retrying.args)
    |> Repo.update!()

    assert ObanCleanupWorker.collapse_duplicate_user_refresh_jobs() == 1
    assert Repo.get!(Oban.Job, retrying.id).state == "cancelled"
    assert Repo.get!(Oban.Job, executing.id).state == "executing"
  end

  defp insert_job(changeset) do
    {:ok, job} = Oban.insert(changeset)
    job
  end
end

# end of user_refresh_duplicate_cleanup_test.exs
