# Unfathomably BE
# File: activity_pub/relayed_create_fetch_contract_test.exs
# Purpose: Acknowledge relayed Creates only after successful origin ingestion.
# Responsibilities: Terminal outcomes, transient retries and public-origin gates.
# Does not bypass signatures for normal deliveries or contact real peers.

defmodule Pleroma.Web.ActivityPub.RelayedCreateFetchContractTest do
  use Pleroma.Web.ConnCase, async: false
  import Mock
  alias Pleroma.Object
  alias Pleroma.Object.Fetcher
  alias Pleroma.Web.ActivityPub.ActivityPubController
  alias Pleroma.Web.Plugs.FederatingPlug
  @object_url "https://relay-boundary.example/objects/post?token=do-not-log"

  defp request(conn, result, public? \\ true) do
    with_mocks [
      {FederatingPlug, [:passthrough], federating?: fn -> true end},
      {Pleroma.HTTP.PublicAddress, [:passthrough], public_url?: fn _id -> public? end},
      {Fetcher, [:passthrough],
       fetch_object_from_id: fn _id ->
         if not public?, do: flunk("private objects must not be fetched")
         result
       end}
    ] do
      ActivityPubController.inbox(conn, %{"type" => "Create", "object" => %{"id" => @object_url}})
    end
  end

  test "an ingested origin object is acknowledged", %{conn: conn} do
    assert json_response(request(conn, {:ok, %Object{data: %{"id" => @object_url}}}), 200) == "ok"
  end

  for {result, status} <- [
        {{:error, :not_found}, 404},
        {{:error, {:http, 404}}, 404},
        {{:error, {:http, 410}}, 410},
        {{:error, :forbidden}, 403},
        {{:error, {:http, 401}}, 403},
        {{:error, {:http, 403}}, 403},
        {{:reject, :policy_refusal}, 403},
        {{:error, "Object containment failed."}, 400},
        {{:error, :private_network_address}, 400}
      ] do
    test "terminal origin #{inspect(result)} is not acknowledged", %{conn: conn} do
      response = request(conn, unquote(Macro.escape(result)))
      assert json_response(response, unquote(status)) == "error, could not fetch relayed activity"
      assert get_resp_header(response, "retry-after") == []
    end
  end

  for result <- [{:error, :timeout}, {:error, {:http, 429}}, {:error, {:http, 503}}, nil] do
    test "retryable origin #{inspect(result)} requests a peer retry", %{conn: conn} do
      response = request(conn, unquote(Macro.escape(result)))
      assert json_response(response, 503) == "error, could not fetch relayed activity"
      assert get_resp_header(response, "retry-after") == ["60"]
    end
  end

  test "diagnostics retain the origin without its credential query", %{conn: conn} do
    log = ExUnit.CaptureLog.capture_log(fn -> request(conn, {:error, :timeout}) end)
    assert log =~ "relay-boundary.example/objects/post"
    assert log =~ "timeout"
    refute log =~ "do-not-log"
  end

  test "a non-public origin is rejected before fetching", %{conn: conn} do
    assert json_response(request(conn, nil, false), 400) ==
             "error, relayed Create requires a public object id"
  end
end

# end of activity_pub/relayed_create_fetch_contract_test.exs
