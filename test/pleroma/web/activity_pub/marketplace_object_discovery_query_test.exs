# Project: Unfathomably
# File: marketplace_object_discovery_query_test.exs
# Purpose: Preserve the object-first marketplace query's optimization boundary.
# Responsibilities: inspect real Ecto SQL without timing-sensitive assertions.
# This file does not replace listing visibility tests or query production data.

defmodule Pleroma.Web.ActivityPub.MarketplaceObjectDiscoveryQueryTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.MarketplaceObjectDiscovery

  setup do
    reference = make_ref()
    receiver = self()
    event = (Repo.config()[:telemetry_prefix] || [:pleroma, :repo]) ++ [:query]

    # Repository telemetry reports the SQL actually sent by discovery. Keep
    # the handler scoped to this test and avoid global logger configuration.
    :ok =
      :telemetry.attach(
        reference,
        event,
        fn _event, _measurements, metadata, _config ->
          if String.contains?(metadata.query, "unfathomably_native_family") do
            send(receiver, {:marketplace_query, reference, metadata.query, metadata.params})
          end
        end,
        nil
      )

    on_exit(fn -> :telemetry.detach(reference) end)
    {:ok, reference: reference}
  end

  test "owner selection stays inside the unflattened object subquery", %{reference: reference} do
    owner = insert(:user, local: true, is_active: true)

    assert %{"items" => [], "scope" => "mine"} =
             MarketplaceObjectDiscovery.search(%{"scope" => "mine", reading_user: owner})

    assert_receive {:marketplace_query, ^reference, sql, params}
    sql = String.downcase(sql)

    assert sql =~ "inner join (select"
    assert sql =~ "coalesce("
    assert sql =~ "offset 0)"
    assert owner.ap_id in params
  end

  test "public discovery applies the public object filter before joining activities", %{
    reference: reference
  } do
    assert %{"scope" => "public"} = MarketplaceObjectDiscovery.search(%{})
    assert_receive {:marketplace_query, ^reference, sql, _params}

    [object_query, activity_join] = String.split(String.downcase(sql), "offset 0)", parts: 2)
    assert object_query =~ "inner join (select"
    assert object_query =~ "unfathomably_native_discoverable"
    refute activity_join =~ "unfathomably_native_discoverable"
    refute object_query =~ "coalesce("
  end
end

# end of marketplace_object_discovery_query_test.exs
