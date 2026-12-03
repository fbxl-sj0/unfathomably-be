# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.HashtagTest do
  use Pleroma.DataCase

  alias Pleroma.Hashtag

  describe "get_or_create_by_name/1" do
    test "returns the canonical row when a hashtag is inserted repeatedly" do
      assert {:ok, %Hashtag{id: id, name: "photography"}} =
               Hashtag.get_or_create_by_name(" Photography ")

      assert {:ok, %Hashtag{id: ^id, name: "photography"}} =
               Hashtag.get_or_create_by_name("PHOTOGRAPHY")
    end
  end

  describe "changeset validations" do
    test "ensure non-blank :name" do
      changeset = Hashtag.changeset(%Hashtag{}, %{name: ""})

      assert {:name, {"can't be blank", [validation: :required]}} in changeset.errors
    end
  end
end
