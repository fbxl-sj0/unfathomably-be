# Pleroma: A lightweight social networking server
# Copyright (c) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.UserRefreshWorkerTest do
  use Pleroma.DataCase, async: true
  use Oban.Testing, repo: Pleroma.Repo

  alias Pleroma.Repo
  alias Pleroma.Workers.UserRefreshWorker

  test "keeps actor refresh work bounded while allowing compatibility lookups" do
    assert UserRefreshWorker.timeout(%Oban.Job{}) == :timer.seconds(30)
  end

  test "does not enqueue another refresh while an older job is retryable" do
    ap_id = "https://remote.example/users/refresh-once"

    first =
      UserRefreshWorker.new(%{"op" => "refresh", "ap_id" => ap_id})
      |> insert_job()

    first
    |> Ecto.Changeset.change(
      state: "retryable",
      inserted_at: DateTime.add(DateTime.utc_now(), -10 * 60, :second)
    )
    |> Repo.update!()

    assert {:ok, repeated} = UserRefreshWorker.enqueue("refresh", %{"ap_id" => ap_id})
    assert repeated.id == first.id
  end

  defp insert_job(changeset) do
    {:ok, job} = Oban.insert(changeset)
    job
  end
end

# end of test/pleroma/workers/user_refresh_worker_test.exs
