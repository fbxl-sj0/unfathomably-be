# Project: Unfathomably ActivityPub
# File: video_comment_policy.ex
# Purpose: Translate PeerTube video comment policy without widening restrictions.
# Owns numeric wire semantics and compatibility with commentsEnabled. Does not
# grant moderation authority, queue approvals, fetch objects, or change storage.
defmodule Pleroma.Web.ActivityPub.VideoCommentPolicy do
  # PeerTube's published VideoCommentPolicy values. Approval permits submitting
  # a comment; publication still belongs to the remote moderator's workflow.
  @enabled 1
  @disabled 2
  @requires_approval 3

  def values, do: [@enabled, @disabled, @requires_approval]

  def comments_enabled(%{"type" => "Video"} = data) do
    cond do
      data["commentsEnabled"] == false -> false
      data["commentsPolicy"] == @disabled -> false
      data["commentsPolicy"] in [@enabled, @requires_approval] -> true
      not is_nil(data["commentsPolicy"]) -> false
      is_boolean(data["commentsEnabled"]) -> data["commentsEnabled"]
      true -> nil
    end
  end

  def comments_enabled(_data), do: nil

  def prepare(%{"type" => "Video"} = object) do
    policy =
      cond do
        object["commentsEnabled"] == false -> @disabled
        object["commentsPolicy"] in values() -> object["commentsPolicy"]
        not is_nil(object["commentsPolicy"]) -> @disabled
        object["commentsEnabled"] == true -> @enabled
        true -> nil
      end

    # Missing metadata is not permission to reopen a foreign video. Local
    # authored videos explicitly store commentsEnabled through their validator.
    if is_nil(policy), do: object, else: Map.put(object, "commentsPolicy", policy)
  end

  def prepare(object), do: object
end

# end of video_comment_policy.ex
