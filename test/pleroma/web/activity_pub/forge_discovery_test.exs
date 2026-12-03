# Unfathomably BE Test Suite
# --------------------------
#
# File: forge_discovery_test.exs
#
# Purpose:
#   Verify that public Forgejo repository capabilities survive discovery.
#
# Responsibilities:
#   - retain issue support for repositories that advertise it
#   - avoid presenting an issue tracker when issues are disabled or unknown
#
# This file intentionally does not contact a live forge or file issues.

defmodule Pleroma.Web.ActivityPub.ForgeDiscoveryTest do
  use Pleroma.DataCase, async: false

  import Tesla.Mock

  alias Pleroma.Web.ActivityPub.ForgeDiscovery

  setup do
    clear_config([:native_discovery, :forge_indexes], ["https://forge.example"])
    :ok
  end

  test "only advertises issue actions for repositories with issues enabled" do
    owner = %{"login" => "alice", "html_url" => "https://forge.example/alice"}

    repositories =
      for {name, has_issues} <- [{"enabled", true}, {"disabled", false}, {"unknown", nil}] do
        %{
          "full_name" => "alice/#{name}",
          "html_url" => "https://forge.example/alice/#{name}",
          "owner" => owner,
          "has_issues" => has_issues,
          "open_issues_count" => 7
        }
      end

    mock(fn %{method: :get} ->
      %Tesla.Env{status: 200, body: Jason.encode!(%{"data" => repositories})}
    end)

    [%{items: items}] = ForgeDiscovery.searches("alice", 20, 0)

    assert %{
             has_issues: true,
             issues_url: "https://forge.example/alice/enabled/issues",
             open_issues_count: 7
           } =
             Enum.find(items, &(&1.title == "alice/enabled"))

    for name <- ["disabled", "unknown"] do
      assert %{has_issues: false, issues_url: nil, open_issues_count: 0} =
               Enum.find(items, &(&1.title == "alice/#{name}"))
    end
  end
end

# end of forge_discovery_test.exs
