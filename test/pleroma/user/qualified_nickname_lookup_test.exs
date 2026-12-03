# Project: Unfathomably account identity tests
# File: qualified_nickname_lookup_test.exs
# Purpose: Keep local aliases distinct from similarly named remote handles.
# Responsibilities: Literal host matching, leading-at syntax and cached lookup.
# This file does not fetch remote actors or change production account state.

defmodule Pleroma.User.QualifiedNicknameLookupTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.User
  alias Pleroma.Web.Endpoint

  @host "social.example.test"

  setup do
    %{user: insert(:user, nickname: "reader")}
  end

  test "accepts bare and fully qualified local handles", %{user: user} do
    with_mock Endpoint, [:passthrough], host: fn -> @host end do
      for nickname <- ["reader", "@reader", "reader@#{@host}", "@reader@#{@host}"] do
        assert %User{id: id} = User.get_by_nickname(nickname)
        assert id == user.id
      end
    end
  end

  test "compares the host without case sensitivity", %{user: user} do
    with_mock Endpoint, [:passthrough], host: fn -> @host end do
      assert %User{id: id} = User.get_by_nickname("reader@SOCIAL.EXAMPLE.TEST")
      assert id == user.id
    end
  end

  test "does not match suffixes, regex lookalikes or malformed host boundaries" do
    with_mock Endpoint, [:passthrough], host: fn -> @host end do
      for nickname <- [
            "reader@#{@host}.evil.test",
            "reader@prefix-#{@host}",
            "reader@socialXexampleXtest",
            "reader@#{@host}:443",
            "reader@#{@host}@evil.test",
            "@@reader@#{@host}",
            "reader@"
          ] do
        assert User.get_by_nickname(nickname) == nil
      end
    end
  end

  test "preserves exact remote account lookup" do
    remote = insert(:user, local: false, nickname: "reader@social.example.test.evil.test")

    with_mock Endpoint, [:passthrough], host: fn -> @host end do
      assert %User{id: id} = User.get_by_nickname("@#{remote.nickname}")
      assert id == remote.id
    end
  end

  test "does not qualify a bare remote alias as a local account" do
    insert(:user, local: false, nickname: "remote_alias")

    with_mock Endpoint, [:passthrough], host: fn -> @host end do
      assert User.get_by_nickname("remote_alias@#{@host}") == nil
    end
  end

  test "cached qualified lookup preserves the same local identity", %{user: user} do
    with_mock Endpoint, [:passthrough], host: fn -> @host end do
      assert %User{id: id} = User.get_cached_by_nickname("@reader@#{@host}")
      assert id == user.id
    end
  end

  test "rejects inputs that are not account handles" do
    for nickname <- [nil, 7, %{}, ["reader"]] do
      assert User.get_by_nickname(nickname) == nil
    end
  end
end

# End of qualified_nickname_lookup_test.exs
