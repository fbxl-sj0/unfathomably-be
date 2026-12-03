# Pleroma: A lightweight social networking server
# Copyright (c) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MastodonAPI.FederatedTargetControllerTest do
  use Pleroma.Web.ConnCase

  import Pleroma.Factory

  alias Pleroma.Instances.Instance

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    :ok
  end

  describe "GET /api/v1/groups/lookup with isolated test origins" do
    setup do: oauth_access(["read:accounts", "read:follows"])

    setup do
      keys = [
        "UNFATHOMABLY_TEST_PRIVATE_FEDERATION_PEERS",
        "UNFATHOMABLY_TEST_PRIVATE_FEDERATION_PEER_ORIGINS"
      ]

      previous = Map.new(keys, &{&1, System.get_env(&1)})
      Enum.each(keys, &System.delete_env/1)

      on_exit(fn ->
        for {key, value} <- previous do
          if value, do: System.put_env(key, value), else: System.delete_env(key)
        end
      end)

      group =
        insert(:user,
          actor_type: "Group",
          local: false,
          nickname: "category@discourse-smoke",
          ap_id: "https://discourse-smoke/ap/actor/category"
        )

      {:ok, group: group}
    end

    test "resolves a cached group at an explicitly allowed HTTPS origin", %{
      conn: conn,
      group: group
    } do
      System.put_env(
        "UNFATHOMABLY_TEST_PRIVATE_FEDERATION_PEER_ORIGINS",
        "https://discourse-smoke"
      )

      response = conn |> get("/api/v1/groups/lookup", %{uri: group.ap_id}) |> json_response(200)
      assert response["id"] == to_string(group.id)
    end

    test "fetches an uncached group only at an explicitly allowed HTTPS origin", %{
      conn: conn,
      group: group
    } do
      actor_id = group.ap_id <> "/fresh"

      System.put_env(
        "UNFATHOMABLY_TEST_PRIVATE_FEDERATION_PEER_ORIGINS",
        "https://discourse-smoke"
      )

      test_process = self()

      actor = %{
        "id" => actor_id,
        "type" => "Group",
        "preferredUsername" => "freshcategory",
        "name" => "Fresh category",
        "inbox" => actor_id <> "/inbox",
        "outbox" => actor_id <> "/outbox",
        "followers" => actor_id <> "/followers"
      }

      Tesla.Mock.mock(fn
        %{method: :get, url: ^actor_id} ->
          send(test_process, :fetched_test_actor)

          %Tesla.Env{
            status: 200,
            body: Jason.encode!(actor),
            headers: [{"content-type", "application/activity+json"}]
          }

        %{method: :get} ->
          %Tesla.Env{status: 404, body: ""}
      end)

      response = conn |> get("/api/v1/groups/lookup", %{uri: actor_id}) |> json_response(200)
      assert response["ap_id"] == actor_id
      assert_receive :fetched_test_actor
    end

    test "rejects an uncached group at an unconfigured private origin", %{
      conn: conn,
      group: group
    } do
      Tesla.Mock.mock(fn _ -> flunk("unlisted private origins must not trigger HTTP") end)

      conn
      |> get("/api/v1/groups/lookup", %{uri: group.ap_id <> "/uncached"})
      |> json_response(404)
    end

    test "does not extend an origin exception to a different port", %{conn: conn, group: group} do
      System.put_env(
        "UNFATHOMABLY_TEST_PRIVATE_FEDERATION_PEER_ORIGINS",
        "https://discourse-smoke:8443"
      )

      Tesla.Mock.mock(fn _ -> flunk("an origin exception must not cover another port") end)

      conn
      |> get("/api/v1/groups/lookup", %{uri: group.ap_id <> "/uncached"})
      |> json_response(404)
    end
  end

  describe "GET /api/v1/discovery/targets" do
    setup do: oauth_access(["read:accounts", "read:follows"])

    test "returns ranked groups and sources in the shared discovery envelope", %{conn: conn} do
      group =
        insert(:user,
          actor_type: "Group",
          local: false,
          nickname: "shared@forum.example",
          ap_id: "https://forum.example/c/shared",
          name: "Shared Target"
        )

      source =
        insert(:user,
          actor_type: "Application",
          local: false,
          nickname: "shared@publisher.example",
          ap_id: "https://publisher.example/wp-json/activitypub/1.0/actors/shared",
          name: "Shared Target"
        )

      native_sources =
        [
          {"bonfire valueflows", "coordination"},
          {"castling", "games"},
          {"forgefed", "development"},
          {"gancio", "events"},
          {"manyfold", "models"},
          {"mobilizon", "events"},
          {"mutual aid", "coordination"},
          {"neodb", "culture"},
          {"vervis", "development"},
          {"wanderer", "routes"},
          {"zenpub", "publishing"}
        ]
        |> Enum.with_index(1)
        |> Enum.map(fn {{software_name, platform_family}, index} ->
          host = "native#{index}.example"

          insert(:instance,
            host: host,
            metadata: %Instance.Pleroma.Instances.Metadata{
              software_name: software_name,
              software_version: "1.0.0"
            }
          )

          user =
            insert(:user,
              actor_type: "Person",
              local: false,
              nickname: "shared@#{host}",
              ap_id: "https://#{host}/users/shared",
              name: "Shared Target"
            )

          {user, platform_family}
        end)

      profile =
        insert(:user,
          actor_type: "Person",
          local: false,
          nickname: "shared@profile.example",
          ap_id: "https://profile.example/users/shared",
          name: "Shared Target"
        )

      response =
        conn
        |> get("/api/v1/discovery/targets?q=shared")
        |> json_response(200)

      assert Enum.map(response, & &1["target_type"]) |> MapSet.new() ==
               MapSet.new(["group", "source"])

      assert %{"target_kind" => _, "target_type" => "group"} =
               Enum.find(response, &(&1["id"] == to_string(group.id)))

      assert %{"source_profile" => _, "target_type" => "source"} =
               Enum.find(response, &(&1["id"] == to_string(source.id)))

      for {native_source, platform_family} <- native_sources do
        assert %{
                 "platform_family" => ^platform_family,
                 "source_profile" => "native_publisher",
                 "target_type" => "source"
               } = Enum.find(response, &(&1["id"] == to_string(native_source.id)))
      end

      refute Enum.any?(response, &(&1["id"] == to_string(profile.id)))
    end
  end
end
