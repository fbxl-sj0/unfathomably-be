# Unfathomably BE
# File: web/api_spec/validation_log_privacy_test.exs
# Purpose: Keep rejected API request bodies out of server logs.
# Responsibilities: Exercise real schema validation and safe diagnostics.
# This file does not register users or contact remote servers.

defmodule Pleroma.Web.ApiSpec.ValidationLogPrivacyTest do
  use Pleroma.DataCase

  import ExUnit.CaptureLog

  alias OpenApiSpex.Plug.PutApiSpec
  alias Pleroma.Web.ApiSpec
  alias Pleroma.Web.ApiSpec.CastAndValidate

  test "missing fields do not log passwords or email addresses from the request body" do
    params = %{
      "email" => "private-address@example.test",
      "password" => "matrix-private-password",
      "agreement" => true
    }

    log = rejected_request_log(params)
    assert log =~ "missing_field"
    assert log =~ "username"
    refute log =~ params["password"]
    refute log =~ params["email"]
  end

  test "malformed credential values stay out of validation diagnostics" do
    params = %{
      "username" => "matrix",
      "email" => "private-address@example.test",
      "password" => %{"secret" => "matrix-nested-password"},
      "agreement" => true
    }

    log = rejected_request_log(params)
    assert log =~ "invalid_type"
    refute log =~ "matrix-nested-password"
    refute log =~ params["email"]
  end

  defp rejected_request_log(params) do
    conn =
      Plug.Test.conn(:post, "/api/v1/accounts")
      |> Plug.Conn.put_req_header("content-type", "application/json")
      |> Map.put(:body_params, params)
      |> Map.put(:params, params)
      |> Map.put(:query_params, %{})
      |> PutApiSpec.call(PutApiSpec.init(module: ApiSpec))

    capture_log(fn ->
      result =
        CastAndValidate.call(conn, CastAndValidate.init(operation_id: "AccountController.create"))

      assert result.status == 400
      assert result.halted
    end)
  end
end

# end of web/api_spec/validation_log_privacy_test.exs
