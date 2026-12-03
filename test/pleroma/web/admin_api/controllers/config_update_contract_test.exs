# Unfathomably administrator configuration contracts
# File: config_update_contract_test.exs
# Purpose: Qualify batch persistence, trusted audit identity and safe diagnostics.
# Does not operate production configuration or create federation activities.

defmodule Pleroma.Web.AdminAPI.ConfigUpdateContractTest do
  use Pleroma.Web.ConnCase

  import ExUnit.CaptureLog
  import Mock
  import Pleroma.Factory

  alias Pleroma.Config.TransferTask
  alias Pleroma.ConfigDB
  alias Pleroma.Repo

  @path "/api/pleroma/admin/config"
  @key :native_config_audit_value
  @secret "PRIVATE-CONFIG-CONTRACT-CREDENTIAL"

  setup do
    clear_config(:configurable_from_database, true)
    clear_config(:database_config_whitelist, nil)
    clear_config(@key)
    clear_config(:rate_limit)
    admin = insert(:user, is_admin: true)
    token = insert(:oauth_admin_token, user: admin)
    conn = build_conn() |> assign(:user, admin) |> assign(:token, token)
    on_exit(fn -> Restarter.Pleroma.refresh() end)
    {:ok, conn: conn, admin: admin}
  end

  defp setting(value), do: %{group: ":pleroma", key: ":native_config_audit_value", value: value}
  defp invalid, do: %{group: ":pleroma", key: ":rate_limit", value: "invalid-rate-limit"}

  defp submit(conn, configs),
    do:
      conn
      |> put_req_header("content-type", "application/json")
      |> post(@path, %{configs: configs})

  test "invalid later entry rolls back creation without changing runtime", %{conn: conn} do
    result = submit(conn, [setting(@secret), invalid()])

    assert json_response_and_validate_schema(result, 400)["error"] ==
             "Invalid configuration. No changes were saved."

    refute result.resp_body =~ @secret
    refute ConfigDB.get_by_params(%{group: :pleroma, key: @key})
    refute Application.get_env(:pleroma, @key)
  end

  test "invalid later entry rolls back an update", %{conn: conn} do
    original = insert(:config, key: @key, value: "before")
    assert submit(conn, [setting(@secret), invalid()]) |> json_response(400)
    assert Repo.get!(ConfigDB, original.id).value == "before"
  end

  test "invalid later entry rolls back a deletion", %{conn: conn} do
    original = insert(:config, key: @key, value: "before")

    assert submit(conn, [
             %{group: ":pleroma", key: ":native_config_audit_value", delete: true},
             invalid()
           ])
           |> json_response(400)

    assert Repo.get!(ConfigDB, original.id).value == "before"
  end

  for body <- [
        %{},
        %{configs: [%{key: ":instance", value: []}]},
        %{configs: [%{group: ":pleroma", value: []}]},
        %{configs: [%{group: ":pleroma", key: ":instance"}]}
      ] do
    test "malformed config body #{inspect(body)} returns a client error", %{conn: conn} do
      response =
        conn
        |> put_req_header("content-type", "application/json")
        |> post(@path, unquote(Macro.escape(body)))

      assert response.status in [400, 422]
      assert Repo.aggregate(ConfigDB, :count) == 0
    end
  end

  test "false is a valid setting value", %{conn: conn} do
    assert submit(conn, [setting(false)]) |> json_response_and_validate_schema(200)
    assert Application.fetch_env(:pleroma, @key) == {:ok, false}
  end

  test "successful secret setting update logs trusted actor but no values", %{
    conn: conn,
    admin: admin
  } do
    log =
      capture_log(fn ->
        assert submit(conn, [Map.put(setting(@secret), :actor_username, "untrusted-actor")])
               |> json_response_and_validate_schema(200)
      end)

    assert Application.get_env(:pleroma, @key) == @secret
    assert log =~ "Admin configuration updated"
    assert log =~ admin.id
    refute log =~ @secret
    refute log =~ "untrusted-actor"
  end

  test "unchanged saved settings do not create a new audit event", %{conn: conn} do
    insert(:config, key: @key, value: "same")
    clear_config(@key, "same")
    log = capture_log(fn -> assert submit(conn, [setting("same")]) |> json_response(200) end)
    refute log =~ "Admin configuration updated"
  end

  test "unchanged database value still repairs runtime drift", %{conn: conn} do
    insert(:config, key: @key, value: "saved")
    clear_config(@key, "drifted")
    assert submit(conn, [setting("saved")]) |> json_response(200)
    assert Application.get_env(:pleroma, @key) == "saved"
  end

  test "no-op save preserves an already pending reboot", %{conn: conn} do
    insert(:config, key: @key, value: "same")
    clear_config(@key, "same")
    Restarter.Pleroma.need_reboot()
    assert Restarter.Pleroma.need_reboot?()
    assert submit(conn, [setting("same")]) |> json_response(200)
    assert Restarter.Pleroma.need_reboot?()
  end

  test "config structs and changesets redact values when inspected" do
    refute inspect(%ConfigDB{group: :pleroma, key: @key, value: @secret}) =~ @secret
    changeset = ConfigDB.changeset(%ConfigDB{}, %{group: :pleroma, key: @key, value: @secret})
    refute inspect(changeset) =~ @secret
  end

  test "request logging filters config payloads and the administrator token" do
    filtered =
      Phoenix.Logger.filter_values(%{"configs" => [setting(@secret)], "admin_token" => @secret})

    refute inspect(filtered) =~ @secret
    assert filtered["configs"] == "[FILTERED]"
    assert filtered["admin_token"] == "[FILTERED]"
  end

  test "deleting a saved nil environment entry does not confuse it with absence" do
    Application.put_env(:pleroma, @key, nil)

    deleted =
      %ConfigDB{group: :pleroma, key: @key, value: "deleted"} |> Ecto.put_meta(state: :deleted)

    assert :ok = TransferTask.load_and_update_env([deleted], false)
    assert Application.fetch_env(:pleroma, @key) == :error
  end

  for operation <- [:stop, :start] do
    test "application #{operation} failures retain categories without secret payloads" do
      app = :native_config_audit_app
      previous = Application.fetch_env(app, @key)

      on_exit(fn ->
        case previous do
          :error -> Application.delete_env(app, @key)
          {:ok, value} -> Application.put_env(app, @key, value)
        end
      end)

      insert(:config, group: app, key: @key, value: @secret)

      with_mock Application, [:passthrough],
        started_applications: fn -> [{app, ~c"contract app", ~c"1"}] end,
        stop: fn target ->
          if target == app do
            if unquote(operation) == :stop, do: {:error, {:contract_error, @secret}}, else: :ok
          else
            :meck.passthrough([target])
          end
        end,
        start: fn target ->
          if target == app,
            do: {:error, {:contract_error, @secret}},
            else: :meck.passthrough([target])
        end do
        log = capture_log(fn -> assert :ok = TransferTask.load_and_update_env([], false) end)
        assert log =~ "Could not restart configured application"
        assert log =~ "contract_error"
        refute log =~ @secret
      end
    end
  end

  test "blocked whitelist entries and the whitelist itself stay unchanged", %{conn: conn} do
    clear_config(:database_config_whitelist, [{:pleroma, :instance}])

    assert submit(conn, [
             setting(@secret),
             %{group: ":pleroma", key: ":database_config_whitelist", value: []}
           ])
           |> json_response(200)

    assert Repo.aggregate(ConfigDB, :count) == 0
    assert Application.get_env(:pleroma, :database_config_whitelist) == [{:pleroma, :instance}]
  end

  test "deleting an absent setting remains an idempotent no-op", %{conn: conn} do
    log =
      capture_log(fn ->
        assert submit(conn, [
                 %{group: ":pleroma", key: ":native_config_audit_value", delete: true}
               ])
               |> json_response(200)
      end)

    refute log =~ "Admin configuration updated"
  end

  test "non-admin cannot configure settings even with admin OAuth scope" do
    user = insert(:user)
    token = insert(:oauth_admin_token, user: user)

    response =
      build_conn() |> assign(:user, user) |> assign(:token, token) |> submit([setting(@secret)])

    assert response.status in [401, 403]
    assert Repo.aggregate(ConfigDB, :count) == 0
  end

  test "admin read scope does not authorize a settings write", %{admin: admin} do
    token = insert(:oauth_token, user: admin, scopes: ["admin:read"])

    response =
      build_conn() |> assign(:user, admin) |> assign(:token, token) |> submit([setting(@secret)])

    assert response.status in [401, 403]
    assert Repo.aggregate(ConfigDB, :count) == 0
  end

  test "anonymous requests cannot configure settings" do
    response = build_conn() |> submit([setting(@secret)])
    assert response.status in [401, 403]
    assert Repo.aggregate(ConfigDB, :count) == 0
  end

  test "transfer failures retain the failure class without values or exception messages" do
    insert(:config, key: @key, value: @secret)

    with_mock Application, [:passthrough],
      put_env: fn group, key, value ->
        if group == :pleroma and key == @key,
          do: raise(ArgumentError, "exception repeats #{@secret}"),
          else: :meck.passthrough([group, key, value])
      end do
      log = capture_log(fn -> assert :ok = TransferTask.load_and_update_env([], false) end)
      assert log =~ "updating env causes error"
      assert log =~ "native_config_audit_value"
      assert log =~ "ArgumentError"
      refute log =~ @secret
      refute log =~ "exception repeats"
    end
  end

  test "unchanged foreign environment settings do not request a restart" do
    previous = Application.fetch_env(:not_real, @key)

    on_exit(fn ->
      case previous do
        :error -> Application.delete_env(:not_real, @key)
        {:ok, value} -> Application.put_env(:not_real, @key, value)
      end
    end)

    Application.put_env(:not_real, @key, "same")
    insert(:config, group: :not_real, key: @key, value: "same")
    log = capture_log(fn -> assert :ok = TransferTask.load_and_update_env([], false) end)
    refute log =~ "not_real is not started"
  end
end

# end of config_update_contract_test.exs
