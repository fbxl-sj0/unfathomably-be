# Project: Unfathomably ActivityPub federation tests
# File: discourse_group_actor_compat_test.exs
# Purpose: Protect the narrow Discourse Group actor representation adapter.
# Responsibilities: Verify request-specific output and cache variation.
# Does not contain: Federation integration tests against a running Discourse peer.

defmodule Pleroma.Web.Plugs.ActivityPub.DiscourseGroupActorCompatTest do
  use ExUnit.Case, async: true

  import Plug.Conn
  import Plug.Test

  alias Pleroma.Web.Plugs.ActivityPub.DiscourseGroupActorCompat

  @moderators "https://social.example/groups/books/collections/moderators"
  @owner "https://social.example/users/alice"
  @activitystreams_accept "application/ld+json; profile=\"https://www.w3.org/ns/activitystreams\""

  test "Discourse receives the owner attribution as a scalar" do
    conn = actor_response("Discourse-ActivityPub/3.5.0", group_actor())

    assert Jason.decode!(conn.resp_body)["attributedTo"] == @owner
    assert get_resp_header(conn, "content-length") == []
    assert Enum.any?(get_resp_header(conn, "vary"), &String.contains?(&1, "User-Agent"))
  end

  test "the ActivityStreams JSON-LD profile gets scalar attribution without a User-Agent" do
    conn = actor_response(nil, group_actor(), @activitystreams_accept)

    assert Jason.decode!(conn.resp_body)["attributedTo"] == @owner
    assert get_resp_header(conn, "content-length") == []

    vary = get_resp_header(conn, "vary") |> Enum.join(",") |> String.downcase()
    assert String.contains?(vary, "accept")
    assert String.contains?(vary, "user-agent")
  end

  test "generic ActivityStreams JSON requests retain the moderator collection attribution" do
    conn = actor_response("Mastodon/4.3.0", group_actor(), "application/activity+json")

    assert Jason.decode!(conn.resp_body)["attributedTo"] == [@moderators, @owner]
  end

  test "other ActivityPub peers retain the moderator collection attribution" do
    conn = actor_response("Mastodon/4.3.0", group_actor())

    assert Jason.decode!(conn.resp_body)["attributedTo"] == [@moderators, @owner]
    assert Enum.any?(get_resp_header(conn, "vary"), &String.contains?(&1, "User-Agent"))
  end

  test "additional attributions are never discarded" do
    actor =
      Map.put(group_actor(), "attributedTo", [
        @moderators,
        @owner,
        "https://social.example/users/bob"
      ])

    conn = actor_response("Discourse-ActivityPub/3.5.0", actor)

    assert Jason.decode!(conn.resp_body)["attributedTo"] == [
             @moderators,
             @owner,
             "https://social.example/users/bob"
           ]

    assert get_resp_header(conn, "vary") == []
  end

  defp actor_response(user_agent, actor, accept \\ nil) do
    conn = conn(:get, "/users/books")
    conn = if user_agent, do: put_req_header(conn, "user-agent", user_agent), else: conn
    conn = if accept, do: put_req_header(conn, "accept", accept), else: conn

    conn
    |> put_resp_header("content-type", "application/activity+json")
    |> put_resp_header("content-length", "999")
    |> DiscourseGroupActorCompat.call([])
    |> resp(200, Jason.encode!(actor))
    |> send_resp()
  end

  defp group_actor do
    %{
      "id" => "https://social.example/groups/books",
      "type" => "Group",
      "attributedTo" => [@moderators, @owner]
    }
  end
end

# end of discourse_group_actor_compat_test.exs
