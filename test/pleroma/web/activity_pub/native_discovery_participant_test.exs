# Project: Unfathomably
# File: native_discovery_participant_test.exs
# Purpose: Preserve creator identity while diversifying native discovery results.
# Responsibilities: Canonical references, source-scoped IDs and stable ordering.
# This file does not fetch providers, create accounts or test popularity scores.

defmodule Pleroma.Web.ActivityPub.NativeDiscoveryParticipantTest do
  use Pleroma.DataCase, async: false

  import Mock

  alias Pleroma.Web.ActivityPub.NativeDiscovery
  alias Pleroma.Web.ActivityPub.PhotoDiscovery

  test "numeric account IDs cannot mask canonical actor URLs" do
    items = [
      item("a1", "one.test", %{id: 1, url: "https://one.test/users/a"}),
      item("a2", "one.test", %{id: 1, url: "https://one.test/users/a"}),
      item("b1", "one.test", %{id: 2, url: "https://one.test/users/b"})
    ]

    result = discover(items)
    assert ids(result) == ["a1", "b1", "a2"]
    assert result.distinct_participants == 2
  end

  test "opaque account IDs retain their source namespace" do
    result =
      discover([
        item("a1", "one.test", %{id: "1"}),
        item("a2", "one.test", %{id: "1"}),
        item("b1", "two.test", %{id: "1"})
      ])

    assert ids(result) == ["a1", "b1", "a2"]
    assert result.distinct_participants == 2
  end

  test "mirrors of one canonical actor retain one participant identity" do
    actor = "https://origin.test/users/creator"

    result =
      discover([
        item("a1", "one.test", %{id: 1, url: actor}),
        item("a2", "two.test", %{id: 99, url: actor})
      ])

    assert result.distinct_participants == 1
  end

  test "inline actor references do not collapse creators into their host" do
    items =
      for {id, actor} <- [{"a1", "a"}, {"a2", "a"}, {"b1", "b"}] do
        id
        |> item("one.test", %{})
        |> Map.put(:attributed_to, %{"id" => "https://one.test/users/#{actor}"})
      end

    result = discover(items)
    assert ids(result) == ["a1", "b1", "a2"]
    assert result.distinct_participants == 2
  end

  test "absolute actor IDs remain global across source mirrors" do
    result =
      discover([
        item("a1", "one.test", %{id: "did:plc:creator"}),
        item("a2", "two.test", %{id: "did:plc:creator"})
      ])

    assert result.distinct_participants == 1
  end

  test "malformed references cannot suppress a usable actor URL" do
    result =
      discover([
        "a1"
        |> item("one.test", %{url: "https://one.test/users/a"})
        |> Map.put(:actor_url, <<255>>),
        "b1"
        |> item("one.test", %{url: "https://one.test/users/b"})
        |> Map.put(:actor_url, String.duplicate("x", 2_049))
      ])

    assert result.distinct_participants == 2
  end

  defp item(id, host, account) do
    %{id: id, family: "photo", source_host: host, account: account}
  end

  defp discover(items) do
    with_mock PhotoDiscovery,
      searches: fn _query, _limit, _offset ->
        [%{items: items, total: length(items), has_more: false}]
      end do
      NativeDiscovery.search(%{"family" => "photo", "limit" => "24"})
    end
  end

  defp ids(result), do: Enum.map(result.items, & &1.id)
end

# end of native_discovery_participant_test.exs
