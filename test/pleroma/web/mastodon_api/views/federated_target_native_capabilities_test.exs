# Unfathomably BE: federated_target_native_capabilities_test.exs
# Verify structural board discovery without software-name guesses or remote fetches.
# Does not authorize topic publication or test stock-peer delivery.

defmodule Pleroma.Web.MastodonAPI.FederatedTargetNativeCapabilitiesTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Web.MastodonAPI.FederatedTargetView

  import Pleroma.Factory

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)

    group =
      insert(:user,
        local: false,
        actor_type: "Group",
        actor_extensions: %{
          "boardTopics" => "https://community.example/groups/1/boardTopics",
          "featureState" => %{"board" => "sm:Open"}
        }
      )

    %{group: group}
  end

  test "advertises an open remote board structurally", %{group: group} do
    assert capabilities(group) == %{board_topics: true, create_board_topics: true}
  end

  test "retains board discovery without offering creation on a closed board", %{group: group} do
    extensions = Map.put(group.actor_extensions, "featureState", %{"board" => "sm:Closed"})

    assert capabilities(%{group | actor_extensions: extensions}) == %{
             board_topics: true,
             create_board_topics: false
           }
  end

  test "accepts the expanded Open vocabulary term", %{group: group} do
    extensions =
      Map.put(group.actor_extensions, "featureState", %{
        "board" => "http://smithereen.software/ns#Open"
      })

    assert capabilities(%{group | actor_extensions: extensions}).create_board_topics
  end

  test "missing or malformed advertised state does not enable topic creation", %{group: group} do
    for state <- [nil, "sm:Open", [], %{}] do
      extensions = Map.put(group.actor_extensions, "featureState", state)
      refute capabilities(%{group | actor_extensions: extensions}).create_board_topics
    end
  end

  test "invalid collections do not become workflow capabilities", %{group: group} do
    for uri <- [
          nil,
          [],
          %{},
          "relative/path",
          "javascript:alert(1)",
          "https://user@host/path",
          String.duplicate("a", 2_049)
        ] do
      extensions = Map.put(group.actor_extensions, "boardTopics", uri)

      assert capabilities(%{group | actor_extensions: extensions}) == %{
               board_topics: false,
               create_board_topics: false
             }
    end
  end

  test "a local group does not inherit a remote-board workflow", %{group: group} do
    assert capabilities(%{group | local: true}) == %{
             board_topics: false,
             create_board_topics: false
           }
  end

  defp capabilities(group) do
    FederatedTargetView.render("group.json", %{
      group: group,
      for: nil,
      refresh_counts: false,
      include_interaction_score: false
    }).native_capabilities
  end
end

# end of federated_target_native_capabilities_test.exs
