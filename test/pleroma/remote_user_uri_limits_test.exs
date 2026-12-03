# Unfathomably BE
# ----------------
#
# File: remote_user_uri_limits_test.exs
#
# Purpose: Keep remote actor references within their database column limits.
#
# Responsibilities:
#   - reject actor identifiers too long for the users table
#   - reject oversized relationship collection URLs before insertion
#
# This file intentionally does NOT test remote HTTP fetching or inbox retries.

defmodule Pleroma.RemoteUserUriLimitsTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.User

  @actor_prefix "https://remote.example/users/"

  test "remote actor ids longer than the database column fail validation" do
    changeset =
      base_params()
      |> Map.put(:ap_id, @actor_prefix <> String.duplicate("a", 256))
      |> then(&User.remote_user_changeset(%User{local: false}, &1))

    assert Keyword.has_key?(changeset.errors, :ap_id)
  end

  test "oversized relationship collection URLs fail validation before insertion" do
    for field <- [:follower_address, :following_address, :featured_address] do
      changeset =
        base_params()
        |> Map.put(field, @actor_prefix <> String.duplicate("a", 256))
        |> then(&User.remote_user_changeset(%User{local: false}, &1))

      assert Keyword.has_key?(changeset.errors, field)
    end
  end

  test "actor references at the column limit remain valid" do
    reference = @actor_prefix <> String.duplicate("a", 255 - byte_size(@actor_prefix))

    changeset =
      base_params()
      |> Map.put(:ap_id, reference)
      |> Map.put(:follower_address, reference)
      |> Map.put(:following_address, reference)
      |> Map.put(:featured_address, reference)
      |> then(&User.remote_user_changeset(%User{local: false}, &1))

    for field <- [:ap_id, :follower_address, :following_address, :featured_address] do
      refute Keyword.has_key?(changeset.errors, field)
    end
  end

  test "a supplied followers URI survives when following is not advertised" do
    params = base_params()
    changeset = User.remote_user_changeset(%User{local: false}, params)

    assert Ecto.Changeset.get_field(changeset, :follower_address) == params.follower_address
    refute Keyword.has_key?(changeset.errors, :follower_address)
  end

  test "a malformed supplied followers URI is not replaced with a guessed collection" do
    changeset =
      base_params()
      |> Map.put(:follower_address, %{"id" => @actor_prefix <> "alice/followers"})
      |> then(&User.remote_user_changeset(%User{local: false}, &1))

    assert Keyword.has_key?(changeset.errors, :follower_address)
  end

  defp base_params do
    %{
      ap_id: @actor_prefix <> "alice",
      nickname: "alice@remote.example",
      name: "Alice",
      follower_address: @actor_prefix <> "alice/followers"
    }
  end
end

# end of remote_user_uri_limits_test.exs
