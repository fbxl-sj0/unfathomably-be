# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.ObjectValidators.CommonValidationsTest do
  use Pleroma.DataCase, async: false

  import Ecto.Changeset
  import Pleroma.Factory

  alias Pleroma.Web.ActivityPub.ObjectValidator
  alias Pleroma.Web.ActivityPub.ObjectValidators.CommonValidations

  setup do
    clear_config([:instance, :federating], true)
    :ok
  end

  defp changeset(changes) do
    {%{}, %{actor: :any, object: :any, id: :any}}
    |> change(changes)
  end

  describe "validate_object_presence/2" do
    test "accepts embedded object references with ids" do
      object = insert(:note)

      changeset =
        %{object: %{"id" => object.data["id"]}}
        |> changeset()
        |> CommonValidations.validate_object_presence()

      assert changeset.valid?
    end

    test "rejects malformed object references without raising" do
      changeset =
        %{object: %{"type" => "Note"}}
        |> changeset()
        |> CommonValidations.validate_object_presence()

      refute changeset.valid?
      assert {:object, {"can't find object", []}} in changeset.errors
    end
  end

  describe "same_domain?/2" do
    test "requires every field to have a real host" do
      refute CommonValidations.same_domain?(
               changeset(%{actor: nil, object: "https://example.com/o/1"})
             )

      refute CommonValidations.same_domain?(
               changeset(%{actor: "not a uri", object: "https://example.com/o/1"})
             )
    end

    test "compares embedded object ids by host" do
      changeset =
        changeset(%{
          actor: "https://example.com/users/alice",
          object: %{"id" => "https://example.com/objects/1"}
        })

      assert CommonValidations.same_domain?(changeset)
    end

    test "compares Unicode and punycode spellings of the same host" do
      changeset =
        changeset(%{
          actor: "https://bücher.example/users/alice",
          object: %{"id" => "https://xn--bcher-kva.example/objects/1"}
        })

      assert CommonValidations.validate_host_match(changeset, [:actor, :object]).valid?
    end
  end

  describe "fetch_actor_and_object/1" do
    test "ignores malformed activity envelopes and object references" do
      for data <- [
            nil,
            [],
            %{"actor" => ["not", "an", "actor"], "object" => nil},
            %{"actor" => "not a url", "object" => ["not", "an", "object"]},
            %{"actor" => %{"id" => ["not", "an", "id"]}, "object" => 123}
          ] do
        assert :ok = ObjectValidator.fetch_actor_and_object(data)
      end
    end

    test "returns transient remote target failures to the receiver worker" do
      actor =
        insert(:user,
          local: false,
          ap_id: "https://mostr.example/users/alice",
          follower_address: "https://mostr.example/users/alice/followers"
        )

      object_id = "https://mostr.example/objects/temporarily-unavailable"

      Tesla.Mock.mock(fn
        %{method: :get, url: ^object_id} -> {:error, :recv_response_timeout}
      end)

      assert {:error, :recv_response_timeout} =
               ObjectValidator.fetch_actor_and_object(%{
                 "type" => "EmojiReact",
                 "actor" => actor.ap_id,
                 "object" => object_id
               })
    end

    test "retries an embedded Video Update when its missing origin object times out" do
      actor =
        insert(:user,
          local: false,
          ap_id: "https://video.example/accounts/alice",
          follower_address: "https://video.example/accounts/alice/followers"
        )

      object_id = "https://video.example/videos/watch/temporarily-unavailable"

      Tesla.Mock.mock(fn
        %{method: :get, url: ^object_id} -> {:error, :recv_response_timeout}
      end)

      assert {:error, :recv_response_timeout} =
               ObjectValidator.fetch_actor_and_object(%{
                 "type" => "Update",
                 "actor" => actor.ap_id,
                 "object" => %{"id" => object_id, "type" => "Video"}
               })
    end
  end
end
