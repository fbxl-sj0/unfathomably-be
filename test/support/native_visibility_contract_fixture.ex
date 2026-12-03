# Project: Unfathomably native visibility contracts
# File: native_visibility_contract_fixture.ex
# Purpose: Build complete stored messages without publishing federation data.
# Responsibilities: SQL-only status, repost, follow and controller fixtures.
# This file does not implement production authorization or network delivery.

defmodule Pleroma.NativeVisibilityContractFixture do
  import Pleroma.Factory

  require Pleroma.Constants

  alias Pleroma.Activity
  alias Pleroma.FollowingRelationship
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Web.Endpoint

  def note(author, visibility, opts \\ []) do
    {to, cc} = audience(author, visibility, opts)

    data = %{
      "id" => Utils.generate_object_id(),
      "type" => "Note",
      "actor" => author.ap_id,
      "to" => to,
      "cc" => cc,
      "context" => Keyword.get(opts, :context, Utils.generate_context_id()),
      "published" => DateTime.utc_now() |> DateTime.to_iso8601(),
      "content" => "Visibility contract fixture",
      "attachment" => [],
      "tag" => [],
      "likes" => [],
      "announcements" => []
    }

    object = insert(:note, user: author, data: data)

    insert(:note_activity,
      user: author,
      note: object,
      local: author.local,
      recipients: to ++ cc,
      data_attrs: %{"cc" => cc}
    )
    |> Map.put(:object, object)
  end

  def announce(booster, post, visibility \\ :public) do
    {to, cc} = audience(booster, visibility, [])

    %Activity{
      actor: booster.ap_id,
      local: booster.local,
      recipients: to ++ cc,
      data: %{
        "id" => Utils.generate_activity_id(),
        "type" => "Announce",
        "actor" => booster.ap_id,
        "object" => post.object.data["id"],
        "to" => to,
        "cc" => cc,
        "context" => post.data["context"],
        "published" => DateTime.utc_now() |> DateTime.to_iso8601()
      }
    }
    |> Repo.insert!()
    |> Map.put(:object, post.object)
  end

  def follow(viewer, author, state \\ :follow_accept) do
    Repo.insert!(%FollowingRelationship{
      follower_id: viewer.id,
      following_id: author.id,
      state: state
    })
  end

  def conn(user, view) do
    Phoenix.ConnTest.build_conn()
    |> Plug.Conn.assign(:user, user)
    |> Plug.Conn.put_private(:phoenix_endpoint, Endpoint)
    |> Plug.Conn.put_private(:phoenix_format, "json")
    |> Phoenix.Controller.put_view(json: view)
  end

  defp audience(author, :public, _opts),
    do: {[Pleroma.Constants.as_public()], [author.follower_address]}

  defp audience(author, :unlisted, _opts),
    do: {[author.follower_address], [Pleroma.Constants.as_public()]}

  defp audience(author, :private, _opts), do: {[author.follower_address], []}
  defp audience(_author, :local, _opts), do: {[Utils.as_local_public()], []}
  defp audience(_author, :direct, opts), do: {[Keyword.fetch!(opts, :recipient).ap_id], []}
end

# End of native_visibility_contract_fixture.ex.
