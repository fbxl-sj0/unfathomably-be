# Project: Unfathomably BE ActivityPub
# File: group_reannounce_stream_test.exs
# Purpose: Keep repeated remote group envelopes from duplicating live posts.
# Responsibilities: Cover persisted group Announce IDs and stream-job deduplication.
# This file intentionally does not exercise ordinary user boosts or remote HTTP.

defmodule Pleroma.Web.ActivityPub.GroupReannounceStreamTest do
  use Pleroma.DataCase, async: true

  import Ecto.Query
  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Constants
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Web.CommonAPI

  require Pleroma.Constants

  test "stores a second remote group envelope without streaming the post twice" do
    author = insert(:user)
    group = insert(:user, actor_type: "Group", local: false)
    {:ok, post} = CommonAPI.post(author, %{status: "public group post"})
    target = Object.normalize(post, fetch: false)

    announce = %{
      "id" => group.ap_id <> "/activities/first",
      "type" => "Announce",
      "actor" => group.ap_id,
      "object" => target.data["id"],
      "to" => [Constants.as_public()],
      "cc" => []
    }

    assert {:ok, %Activity{} = first, _meta} =
             Pipeline.common_pipeline(announce, local: false)

    assert {:ok, %Activity{} = second, _meta} =
             Pipeline.common_pipeline(
               Map.put(announce, "id", group.ap_id <> "/activities/second"),
               local: false
             )

    assert first.id != second.id

    jobs =
      Oban.Job
      |> where([job], job.worker == "Pleroma.Workers.AnnounceStreamWorker")
      |> where([job], fragment("?->>'activity_id'", job.args) in ^[first.id, second.id])
      |> Repo.all()

    assert Enum.map(jobs, & &1.args["activity_id"]) == [first.id]
  end
end

# end of group_reannounce_stream_test.exs
