# Unfathomably BE: federated_target_privacy_test.exs
# Verify group count projections preserve account privacy and owner access.
# This file does not test membership mutation or federation delivery.

defmodule Pleroma.Web.MastodonAPI.FederatedTargetPrivacyTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Web.MastodonAPI.FederatedTargetView

  import Pleroma.Factory

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)

    group =
      insert(:user,
        local: false,
        actor_type: "Group",
        follower_count: 37,
        hide_followers: true,
        hide_followers_count: true
      )

    %{group: group}
  end

  test "anonymous group cards do not reveal hidden counts", %{group: group} do
    assert render_group(group, nil).members_count == 0
  end

  test "another authenticated account does not reveal hidden counts", %{group: group} do
    assert render_group(group, insert(:user)).members_count == 0
  end

  test "the actor can still see its own hidden count", %{group: group} do
    assert render_group(group, group).members_count == 37
  end

  test "public follower collections retain their count", %{group: group} do
    assert render_group(%{group | hide_followers: false}, nil).members_count == 37
    assert render_group(%{group | hide_followers_count: false}, nil).members_count == 37
  end

  defp render_group(group, viewer) do
    FederatedTargetView.render("group.json", %{
      group: group,
      for: viewer,
      refresh_counts: false
    })
  end
end

# end of federated_target_privacy_test.exs
