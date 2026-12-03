# Unfathomably BE - activity_delivery_index_test.exs
# Tests delivery-state updates through normalized object references.
# Does not publish activities or modify remote delivery authorization.

defmodule Pleroma.ActivityDeliveryIndexTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Activity
  alias Pleroma.Repo

  import Pleroma.Factory

  test "marks both URI and embedded local Create references as delivered" do
    target = "https://example.com/objects/delivered"
    uri_activity = create_activity(target)
    embedded_activity = create_activity(%{"id" => target, "type" => "Note"})

    assert :ok == Activity.mark_object_federated(target)
    assert Repo.get!(Activity, uri_activity.id).federated
    assert Repo.get!(Activity, embedded_activity.id).federated
  end

  test "does not mark unrelated, remote or non-Create activities" do
    target = "https://example.com/objects/target"
    unrelated = create_activity(target <> "/other")
    remote = create_activity(target, local: false)
    update = create_activity(target, type: "Update")

    assert :ok == Activity.mark_object_federated(target)

    for activity <- [unrelated, remote, update] do
      refute Repo.get!(Activity, activity.id).federated
    end
  end

  test "profile updates without a Create remain an idempotent no-op" do
    activity = create_activity("https://example.com/objects/unrelated")

    assert :ok == Activity.mark_object_federated("https://example.com/users/alice")
    assert :ok == Activity.mark_object_federated("https://example.com/users/alice")
    refute Repo.get!(Activity, activity.id).federated
  end

  defp create_activity(object, opts \\ []) do
    activity = build(:note_activity)

    data =
      activity.data
      |> Map.put("object", object)
      |> Map.put("type", Keyword.get(opts, :type, "Create"))

    activity
    |> Map.put(:data, data)
    |> Map.put(:local, Keyword.get(opts, :local, true))
    |> Map.put(:federated, false)
    |> Repo.insert!()
  end
end

# end of activity_delivery_index_test.exs
