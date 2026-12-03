# Project: Unfathomably ActivityPub inbox
# File: inbox_handoff_test.exs
# Purpose: Prove HTTP acceptance follows a successful durable job handoff.
# Responsibilities: Shared, addressed and signature-retry ingress failures.
# Does not deliver test activities to remote servers or run queued workers.

defmodule Pleroma.Web.ActivityPub.InboxHandoffTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPubController
  alias Pleroma.Web.ActivityPub.FollowersSynchronization

  import ExUnit.CaptureLog
  import Mock
  import Pleroma.Factory

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    :ok
  end

  test "shared inbox acknowledges durable work before synchronization", %{conn: conn} do
    with_handoff({:ok, %Oban.Job{id: 73}}, fn ->
      response = ActivityPubController.inbox(signed(conn), activity())

      assert json_response(response, 200) == "ok"
      assert get_resp_header(response, "retry-after") == []
      assert_receive {:handoff, %{"op" => "incoming_ap_doc"}}
      assert_receive :followers_synchronized
    end)
  end

  test "shared inbox does not acknowledge rejected work", %{conn: conn} do
    with_handoff({:error, :queue_unavailable}, fn ->
      response = ActivityPubController.inbox(signed(conn), activity())

      assert_retryable(response)
      assert_receive {:handoff, %{"op" => "incoming_ap_doc"}}
      refute_receive :followers_synchronized
    end)
  end

  test "addressed inbox acknowledges durable work", %{conn: conn} do
    {conn, params, recipient} = addressed_activity(conn)
    recipient_id = recipient.id
    recipient_ap_id = recipient.ap_id

    with_handoff({:ok, %Oban.Job{id: 74}}, fn ->
      response = ActivityPubController.inbox(conn, params)

      assert json_response(response, 200) == "ok"

      assert_receive {:handoff,
                      %{
                        "op" => "incoming_ap_doc",
                        "inbox_recipient_id" => ^recipient_id,
                        "inbox_recipient_ap_id" => ^recipient_ap_id
                      }}

      assert_receive :followers_synchronized
    end)
  end

  test "addressed inbox does not synchronize rejected work", %{conn: conn} do
    {conn, params, recipient} = addressed_activity(conn)
    recipient_id = recipient.id

    with_handoff({:error, :queue_unavailable}, fn ->
      assert_retryable(ActivityPubController.inbox(conn, params))

      assert_receive {:handoff,
                      %{"op" => "incoming_ap_doc", "inbox_recipient_id" => ^recipient_id}}

      refute_receive :followers_synchronized
    end)
  end

  test "signature recovery acknowledges a durable retry job", %{conn: conn} do
    with_handoff({:ok, %Oban.Job{id: 75}}, fn ->
      response = ActivityPubController.inbox(assign(conn, :valid_signature, false), activity())

      assert json_response(response, 200) == "ok"
      assert_receive {:handoff, %{"op" => "incoming_failed_signature_ap_doc"}}
      refute_receive :followers_synchronized
    end)
  end

  test "signature recovery does not acknowledge a rejected retry job", %{conn: conn} do
    with_handoff({:error, :queue_unavailable}, fn ->
      response = ActivityPubController.inbox(assign(conn, :valid_signature, false), activity())

      assert_retryable(response)
      assert_receive {:handoff, %{"op" => "incoming_failed_signature_ap_doc"}}
      refute_receive :followers_synchronized
    end)
  end

  test "an already durable uniqueness conflict remains accepted", %{conn: conn} do
    with_handoff({:ok, %Oban.Job{id: 73, conflict?: true}}, fn ->
      assert "ok" == json_response(ActivityPubController.inbox(signed(conn), activity()), 200)
      assert_receive {:handoff, %{"op" => "incoming_ap_doc"}}
      assert_receive :followers_synchronized
    end)
  end

  test "rejected work can be retried without losing the activity", %{conn: conn} do
    params = activity()

    with_handoff({:error, :queue_unavailable}, fn ->
      assert_retryable(ActivityPubController.inbox(signed(conn), params))
      assert_receive {:handoff, %{"params" => ^params}}
      refute_receive :followers_synchronized
    end)

    with_handoff({:ok, %Oban.Job{id: 76}}, fn ->
      assert "ok" == json_response(ActivityPubController.inbox(signed(conn), params), 200)
      assert_receive {:handoff, %{"params" => ^params}}
      assert_receive :followers_synchronized
    end)
  end

  test "invalid JSON is rejected before any job insertion", %{conn: conn} do
    params = put_in(activity(), ["object", "content"], "before" <> <<0>> <> "after")

    with_handoff({:ok, %Oban.Job{id: 77}}, fn ->
      assert json_response(ActivityPubController.inbox(signed(conn), params), 400) ==
               "error, invalid ActivityPub JSON"

      refute_receive {:handoff, _args}
      refute_receive :followers_synchronized
    end)
  end

  test "host mismatch is rejected before any job insertion", %{conn: conn} do
    conn = conn |> signed() |> assign(:valid_host_header, false)

    with_handoff({:ok, %Oban.Job{id: 77}}, fn ->
      assert json_response(ActivityPubController.inbox(conn, activity()), 400) ==
               "error, host header mismatch"

      refute_receive {:handoff, _args}
      refute_receive :followers_synchronized
    end)
  end

  test "missing signatures on non-Create activities stay rejected", %{conn: conn} do
    params = Map.put(activity(), "type", "Like")

    with_handoff({:ok, %Oban.Job{id: 77}}, fn ->
      assert json_response(ActivityPubController.inbox(conn, params), 400) ==
               "error, missing HTTP Signature"

      refute_receive {:handoff, _args}
      refute_receive :followers_synchronized
    end)
  end

  test "queue diagnostics do not log rejected private payloads", %{conn: conn} do
    secret = "private inbox payload must not be logged"
    changeset = %Ecto.Changeset{errors: [args: {"invalid", []}], changes: %{args: secret}}

    log =
      capture_log(fn ->
        with_handoff({:error, changeset}, fn ->
          params = put_in(activity(), ["object", "content"], secret)
          assert_retryable(ActivityPubController.inbox(signed(conn), params))
        end)
      end)

    assert log =~ "ActivityPub inbox enqueue failed"
    assert log =~ "invalid_fields"
    refute log =~ secret
  end

  defp signed(conn) do
    conn
    |> assign(:valid_signature, true)
    |> assign(:valid_host_header, true)
  end

  defp assert_retryable(conn) do
    assert json_response(conn, 503) == "error, could not queue activity"
    assert get_resp_header(conn, "retry-after") == ["60"]
  end

  defp activity do
    %{
      "id" => "https://remote.example/activities/queue-handoff",
      "type" => "Create",
      "actor" => "https://remote.example/users/alice",
      "to" => ["https://www.w3.org/ns/activitystreams#Public"],
      "object" => %{
        "id" => "https://remote.example/objects/queue-handoff",
        "type" => "Note",
        "content" => "Durable inbox handoff."
      }
    }
  end

  defp addressed_activity(conn) do
    %User{} = recipient = insert(:user)
    %User{} = actor = insert(:user, local: false)

    params =
      activity()
      |> Map.put("actor", actor.ap_id)
      |> Map.put("to", [recipient.ap_id])

    # Only the router owns the personal inbox identity. A JSON nickname is not
    # a path parameter and must not turn this into a disguised shared-inbox test.
    conn = %{
      signed(conn)
      | path_params: %{"nickname" => recipient.nickname},
        request_path: "/users/#{recipient.nickname}/inbox"
    }

    {conn, params, recipient}
  end

  # Replace only Oban's insertion boundary. Real Federator job construction
  # still runs, but no activity can reach a worker or leave the private QA DB.
  defp with_handoff(result, operation) do
    with_mocks([
      {Oban, [:passthrough],
       [
         insert: fn changeset ->
           send(self(), {:handoff, changeset.changes.args})
           result
         end,
         insert: fn changeset, _options ->
           send(self(), {:handoff, changeset.changes.args})
           result
         end
       ]},
      {FollowersSynchronization, [:passthrough],
       [
         maybe_enqueue: fn _conn, _params ->
           assert_called(Oban.insert(:_, :_))
           send(self(), :followers_synchronized)
           :ok
         end
       ]}
    ]) do
      operation.()
    end
  end
end

# end of inbox_handoff_test.exs
