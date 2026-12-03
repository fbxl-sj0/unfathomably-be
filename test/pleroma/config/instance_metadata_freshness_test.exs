# Project: Unfathomably runtime configuration
# File: instance_metadata_freshness_test.exs
# Purpose: Exercise current metadata and ConfigDB's typed value boundary.
# Responsibilities: Local HTTP freshness, capability changes and value transfer.
# Does not prove remote-node propagation or restart-required service readiness.

defmodule Pleroma.Config.InstanceMetadataFreshnessTest do
  use Pleroma.Web.ConnCase, async: false

  alias Pleroma.Config
  alias Pleroma.Config.TransferTask
  alias Pleroma.ConfigDB
  alias Pleroma.Repo
  alias Pleroma.Web.MastodonAPI.InstanceView

  setup do
    initial = Application.get_all_env(:pleroma)

    on_exit(fn ->
      before_keys = Keyword.keys(initial)

      for {key, _} <- Application.get_all_env(:pleroma), key not in before_keys do
        Application.delete_env(:pleroma, key)
      end

      for {key, value} <- initial, do: Application.put_env(:pleroma, key, value)
    end)

    Config.put(:configurable_from_database, true)
    :ok
  end

  test "v1 HTTP metadata reflects changed runtime limits", %{conn: conn} do
    Config.put([:instance, :limit], 23_001)
    first = conn |> get("/api/v1/instance") |> json_response(200)
    assert first["configuration"]["statuses"]["max_characters"] == 23_001
    Config.put([:instance, :limit], 31_001)
    second = build_conn() |> get("/api/v1/instance") |> json_response(200)
    assert second["configuration"]["statuses"]["max_characters"] == 31_001
    assert second["max_toot_chars"] == 31_001
  end

  test "v2 HTTP metadata reflects changed runtime limits", %{conn: conn} do
    Config.put([:instance, :limit], 24_001)

    assert (conn
            |> get("/api/v2/instance")
            |> json_response(200))["configuration"]["statuses"]["max_characters"] == 24_001

    Config.put([:instance, :limit], 32_001)

    assert (build_conn()
            |> get("/api/v2/instance")
            |> json_response(200))["configuration"]["statuses"]["max_characters"] == 32_001
  end

  test "feature metadata does not retain an old runtime flag" do
    Config.put([:instance, :profile_directory], false)
    refute "profile_directory" in InstanceView.features()
    Config.put([:instance, :profile_directory], true)
    assert "profile_directory" in InstanceView.features()
    Config.put([:instance, :profile_directory], false)
    refute "profile_directory" in InstanceView.features()
  end

  test "ConfigDB transfer publishes the typed branding value rather than its row" do
    value = [
      soapbox_fe: %{
        "logo" => nil,
        "showUsers" => false,
        "branding" => %{"banner" => "https://native142.invalid/banner.png"}
      }
    ]

    row = Repo.insert!(%ConfigDB{group: :pleroma, key: :frontend_configurations, value: value})
    assert Repo.get!(ConfigDB, row.id).value == value
    assert :ok = TransferTask.load_and_update_env([], false)
    branding = Config.get([:frontend_configurations, :soapbox_fe])
    assert is_map(branding)
    assert branding["logo"] == nil
    assert branding["showUsers"] == false
    assert branding["branding"]["banner"] == "https://native142.invalid/banner.png"
    refute Map.has_key?(branding, :__struct__)
    refute Map.has_key?(branding, "value")
  end

  test "deleting a ConfigDB override restores its default value rather than its model" do
    row =
      Repo.insert!(%ConfigDB{
        group: :pleroma,
        key: :instance,
        value: [name: "Native142 temporary title"]
      })

    assert :ok = TransferTask.load_and_update_env([], false)
    assert Config.get([:instance, :name]) == "Native142 temporary title"
    deleted = Repo.delete!(row)
    assert :ok = TransferTask.load_and_update_env([deleted], false)
    assert Config.get(:instance) == Config.Holder.default_config(:pleroma, :instance)
  end
end

# end of instance_metadata_freshness_test.exs
