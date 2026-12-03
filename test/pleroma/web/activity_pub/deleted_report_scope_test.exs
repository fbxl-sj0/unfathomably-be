# Unfathomably BE: deleted_report_scope_test.exs
# Purpose: Check that staff report lookup never revives removed interactions.
# Responsibilities: Undo persistence, unrelated likes and Tombstone replacement.
# Does not implement post recovery or broaden deleted-content visibility.

defmodule Pleroma.Web.ActivityPub.DeletedReportScopeTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Web.CommonAPI

  import Pleroma.Factory

  test "report lookup and resolution do not revive an undone like" do
    author = insert(:user)
    reader = insert(:user)
    {:ok, post} = CommonAPI.post(author, %{status: "Reported fixture"})
    {:ok, other} = CommonAPI.post(author, %{status: "Unrelated fixture"})
    post_object_id = Object.normalize(post, fetch: false).data["id"]
    other_object_id = Object.normalize(other, fetch: false).data["id"]
    {:ok, _} = CommonAPI.favorite(reader, post.id)
    {:ok, _} = CommonAPI.unfavorite(post.id, reader)
    {:ok, _} = CommonAPI.favorite(reader, other.id)

    # Activity.object is a preloaded snapshot from before these mutations.
    # Check the stored rows on both sides of the report operation.
    assert Object.get_by_ap_id(post_object_id).data["like_count"] == 0
    assert Object.get_by_ap_id(other_object_id).data["like_count"] == 1

    {:ok, report} =
      CommonAPI.report(reader, %{
        account_id: author.id,
        status_ids: [post.id],
        comment: "Owned report"
      })

    assert %Activity{data: %{"type" => "Flag"}} = Activity.get_report(report.id)
    assert {:ok, _} = CommonAPI.update_report_state(report.id, "resolved")
    assert Object.get_by_ap_id(post_object_id).data["like_count"] == 0
    assert Object.get_by_ap_id(other_object_id).data["like_count"] == 1
  end

  test "deleted report lookup cannot restore interaction snapshots" do
    author = insert(:user)
    reader = insert(:user)
    {:ok, post} = CommonAPI.post(author, %{status: "Deleted reported fixture"})
    object_id = Object.normalize(post, fetch: false).data["id"]
    {:ok, _} = CommonAPI.favorite(reader, post.id)
    {:ok, _} = CommonAPI.unfavorite(post.id, reader)

    {:ok, report} =
      CommonAPI.report(reader, %{
        account_id: author.id,
        status_ids: [post.id],
        comment: "Owned report"
      })

    assert {:ok, _} = CommonAPI.delete(post.id, author)
    assert %Activity{} = Activity.get_report(report.id)
    assert {:ok, _} = CommonAPI.update_report_state(report.id, "resolved")
    tombstone = Object.get_by_ap_id(object_id)
    assert tombstone.data["type"] == "Tombstone"
    refute Map.has_key?(tombstone.data, "likes")
    refute Map.has_key?(tombstone.data, "like_count")
  end
end

# end of deleted_report_scope_test.exs
