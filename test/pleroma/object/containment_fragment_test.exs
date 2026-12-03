# Unfathomably BE - containment_fragment_test.exs
# Tests opaque activity fragments without relaxing HTTP origin authority.
# This file does not fetch peers, validate signatures or access the database.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Object.ContainmentFragmentTest do
  use ExUnit.Case, async: true

  alias Pleroma.Object.Containment

  @actor "https://bookwyrm.example/user/reader"

  test "BookWyrm's nested Undo fragment retains its HTTP origin" do
    id = @actor <> "#follows/1#undo"

    assert Containment.same_origin?(id, @actor)
    assert Containment.contain_origin(id, %{"actor" => @actor}) == :ok
  end

  test "fragment text cannot acquire another host's authority" do
    id = "https://other.example/user/reader#https://bookwyrm.example#undo"

    refute Containment.same_origin?(id, @actor)
    assert Containment.contain_origin(id, %{"actor" => @actor}) == :error
  end

  test "nested fragments do not bypass scheme port or userinfo checks" do
    for id <- [
          "http://bookwyrm.example/user/reader#follows/1#undo",
          "https://bookwyrm.example:444/user/reader#follows/1#undo",
          "https://other@bookwyrm.example/user/reader#follows/1#undo",
          "https://bookwyrm.example@other.example/user/reader#follows/1#undo"
        ] do
      refute Containment.same_origin?(id, @actor)
      assert Containment.contain_origin(id, %{"actor" => @actor}) == :error
    end
  end

  test "the entire identifier remains subject to control character validation" do
    for suffix <- ["\n", "\r", "\t", " ", <<0>>, <<127>>, <<255>>] do
      refute Containment.same_origin?(@actor <> "#follows/1#undo" <> suffix, @actor)
    end
  end

  test "opaque fragments do not make malformed or hostless URLs valid" do
    for id <- ["not-a-url#undo#again", "https:///missing-host#undo#again", "#undo#again"] do
      refute Containment.same_origin?(id, @actor)
    end
  end
end

# end of containment_fragment_test.exs
