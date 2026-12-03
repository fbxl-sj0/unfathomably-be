# Project: Unfathomably ActivityPub
# File: video_comment_policy_test.exs
# Verify comment-policy persistence, outbound representations and local reply
# affordances. Native delivery is tested by the stock public PeerTube lane.
defmodule Pleroma.Web.ActivityPub.VideoCommentPolicyTest do
  use Pleroma.DataCase

  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.JSONLDContext
  alias Pleroma.Web.ActivityPub.ObjectValidators.AudioImageVideoValidator
  alias Pleroma.Web.ActivityPub.ObjectView
  alias Pleroma.Web.ActivityPub.ReplyPolicy
  alias Pleroma.Web.ActivityPub.VideoCommentPolicy
  alias Pleroma.Web.ActivityPub.VideoObjectDiscovery

  import Pleroma.Factory

  @public "https://www.w3.org/ns/activitystreams#Public"

  test "outgoing enabled video advertises PeerTube's enabled policy" do
    assert %{"commentsPolicy" => 1} =
             VideoCommentPolicy.prepare(video(%{"commentsEnabled" => true}))
  end

  test "explicitly disabled comments remain disabled" do
    assert %{"commentsPolicy" => 2} =
             VideoCommentPolicy.prepare(
               video(%{"commentsEnabled" => false, "commentsPolicy" => 1})
             )
  end

  test "explicit disabled and approval policies are not widened" do
    for policy <- [2, 3] do
      assert %{"commentsPolicy" => ^policy} =
               VideoCommentPolicy.prepare(
                 video(%{"commentsEnabled" => true, "commentsPolicy" => policy})
               )
    end
  end

  test "unknown policy is not translated into permission" do
    for policy <- [0, 4, "bad", %{}] do
      data = video(%{"commentsPolicy" => policy, "commentsEnabled" => true})
      refute VideoCommentPolicy.comments_enabled(data)
      assert VideoCommentPolicy.prepare(data)["commentsPolicy"] == 2
    end
  end

  test "missing policy remains unspecified and unrelated object types are unchanged" do
    data = video(%{})
    refute Map.has_key?(VideoCommentPolicy.prepare(data), "commentsPolicy")
    note = %{"type" => "Note", "commentsEnabled" => true}
    assert VideoCommentPolicy.prepare(note) == note
  end

  test "validator retains the three native numeric policies" do
    for policy <- [1, 2, 3] do
      assert {:ok, object} =
               video(%{"commentsPolicy" => policy})
               |> AudioImageVideoValidator.cast_and_apply()

      assert object.commentsPolicy == policy
    end
  end

  test "canonical object rendering emits the enabled policy" do
    author = insert(:user)
    object = insert(:note, user: author, data: %{"type" => "Video", "commentsEnabled" => true})
    assert ObjectView.render("object.json", %{object: object})["commentsPolicy"] == 1
  end

  test "disabled numeric video policy locks replies even with legacy default true" do
    author = insert(:user)
    object = insert(:note, user: author, data: %{"type" => "Video", "commentsPolicy" => 2})
    refute ReplyPolicy.open?(object)
    assert {:error, :locked} = ReplyPolicy.allowed?(object, insert(:user))
    assert :ok = ReplyPolicy.allowed?(object, author)
  end

  test "approval policy permits comment submission without becoming enabled policy" do
    object = %Object{data: video(%{"commentsPolicy" => 3})}
    assert ReplyPolicy.open?(object)
    assert VideoCommentPolicy.prepare(object.data)["commentsPolicy"] == 3
  end

  test "numeric video policy does not lock a Note" do
    assert ReplyPolicy.open?(%Object{data: %{"type" => "Note", "commentsPolicy" => 2}})
  end

  test "received video discovery honors numeric policy before contradictory canReply" do
    author = insert(:user, local: false)

    for {policy, expected} <- [{1, true}, {2, false}, {3, true}] do
      data =
        video(%{
          "commentsPolicy" => policy,
          "canReply" => if(policy == 1, do: nil, else: @public)
        })

      object = insert(:note, user: author, data: data)
      insert(:note_activity, user: author, note: object, local: false, recipients: [@public])

      item =
        Enum.find(VideoObjectDiscovery.search(%{}).items, &(&1.activitypub_url == data["id"]))

      assert item
      assert item.comments_enabled == expected
    end
  end

  test "outbound JSON-LD defines the policy term" do
    assert Enum.any?(JSONLDContext.outbound(), fn
             %{"commentsPolicy" => "https://joinpeertube.org/ns#commentsPolicy"} -> true
             _ -> false
           end)
  end

  defp video(extra) do
    id = "https://video.example/videos/watch/#{Ecto.UUID.generate()}"

    Map.merge(
      %{
        "id" => id,
        "type" => "Video",
        "name" => "Video policy fixture",
        "actor" => "https://video.example/accounts/alice",
        "attributedTo" => "https://video.example/accounts/alice",
        "context" => id,
        "to" => [@public],
        "cc" => [],
        "attachment" => [%{"type" => "Video", "mediaType" => "video/mp4", "url" => id <> ".mp4"}],
        "url" => id
      },
      extra
    )
  end
end

# end of video_comment_policy_test.exs
