# Project: Unfathomably BE
# File: repeat_visibility_test.exs
# Purpose: Protect Announce creation from invisible source posts.
# Responsibilities: Exercise the repeat visibility guard for private and public posts.
# This file does not test remote delivery or frontend rendering.

defmodule Pleroma.Web.CommonAPI.RepeatVisibilityTest do
  use Pleroma.DataCase

  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.CommonAPI

  import ExUnit.CaptureLog
  import Pleroma.Factory

  test "an actor cannot repeat a post they cannot see" do
    author = insert(:user)
    outsider = insert(:user)

    {:ok, post} = CommonAPI.post(author, %{status: "Private post", visibility: "private"})

    refute Visibility.visible_for_user?(post, outsider)
    assert {:error, :not_found} = CommonAPI.repeat(post.id, outsider)
  end

  test "a public post remains repeatable" do
    author = insert(:user)
    other = insert(:user)

    {:ok, post} = CommonAPI.post(author, %{status: "Public post"})

    assert {:ok, _repeat} = CommonAPI.repeat(post.id, other)
  end

  test "repeating a post does not lazily normalize an unpreloaded activity object" do
    author = insert(:user)
    other = insert(:user)

    {:ok, post} = CommonAPI.post(author, %{status: "Public post"})

    log =
      capture_log(fn ->
        assert {:ok, _repeat} = CommonAPI.repeat(post.id, other)
      end)

    refute log =~ "Pleroma.Web.CommonAPI, :repeat, 3"
  end
end

# end of repeat_visibility_test.exs
