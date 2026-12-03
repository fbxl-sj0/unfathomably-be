# Unfathomably BE: remote group deletion authority.
# Exercises a remote moderator's cross-instance Delete and its refusal cases.
# This file does not test local group management or delivery signatures.
defmodule Pleroma.Web.ActivityPub.ObjectValidators.RemoteGroupDeleteValidationTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.ObjectValidator

  test "a remote group moderator may delete an addressed cross-instance post" do
    collection_url = "https://startrek.example/c/startrek/moderators"

    group =
      insert(:user,
        local: false,
        actor_type: "Group",
        ap_id: "https://startrek.example/c/startrek",
        attributed_to_address: collection_url
      )

    moderator =
      insert(:user, local: false, ap_id: "https://startrek.example/u/moderator")

    outsider = insert(:user, local: false, ap_id: "https://startrek.example/u/outsider")
    author = insert(:user, local: false, ap_id: "https://other.example/u/author")

    {:ok, addressed} =
      Object.create(%{
        "id" => "https://other.example/comment/addressed",
        "type" => "Note",
        "attributedTo" => author.ap_id,
        "audience" => [group.ap_id],
        "content" => "A post in the community"
      })

    {:ok, unrelated} =
      Object.create(%{
        "id" => "https://other.example/comment/unrelated",
        "type" => "Note",
        "attributedTo" => author.ap_id,
        "content" => "A post outside the community"
      })

    collection = %{
      "id" => collection_url,
      "type" => "OrderedCollection",
      "orderedItems" => [moderator.ap_id]
    }

    with_mock Pleroma.Object.Fetcher,
      fetch_and_contain_remote_collection_from_id: fn ^collection_url -> {:ok, collection} end do
      assert {:ok, _, _} = ObjectValidator.validate(delete_for(moderator, addressed), [])
      assert {:error, _} = ObjectValidator.validate(delete_for(outsider, addressed), [])
      assert {:error, _} = ObjectValidator.validate(delete_for(moderator, unrelated), [])
    end
  end

  defp delete_for(actor, object) do
    %{
      "id" => "#{actor.ap_id}/delete/#{System.unique_integer([:positive])}",
      "type" => "Delete",
      "actor" => actor.ap_id,
      "object" => object.data["id"],
      "to" => ["https://www.w3.org/ns/activitystreams#Public"],
      "cc" => []
    }
  end
end

# end of remote_group_delete_validation_test.exs
