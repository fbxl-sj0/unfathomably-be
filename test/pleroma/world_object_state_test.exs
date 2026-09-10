# Unfathomably Worlds workspace state tests
# ------------------------------------------
#
# File: world_object_state_test.exs
#
# Purpose:
#   Protect private native-object state against stale concurrent writes.
#
# Responsibilities:
#   * retain the current state when an old editor submits a stale revision
#   * exercise the same revision contract used by Worlds browser controls
#
# This file intentionally does NOT test public ActivityPub publication.

defmodule Pleroma.WorldObjectStateTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.WorldObjectState

  test "a stale workspace revision cannot overwrite newer progress" do
    user = insert(:user)
    object_uri = "https://models.example.test/models/reader-safe-model"

    assert {:ok, entry} =
             WorldObjectState.put(user, %{
               "object_uri" => object_uri,
               "family" => "models",
               "state" => "printing",
               "progress" => 20,
               "progress_unit" => "percent"
             })

    assert {:error, :stale_world_object_state} =
             WorldObjectState.put(user, %{
               "object_uri" => object_uri,
               "family" => "models",
               "state" => "printed",
               "expected_updated_at" => "2000-01-01T00:00:00"
             })

    assert %WorldObjectState{state: "printing", progress: 20.0, updated_at: updated_at} =
             WorldObjectState.get(user, object_uri)

    assert updated_at == entry.updated_at
  end
end

# end of test/pleroma/world_object_state_test.exs
