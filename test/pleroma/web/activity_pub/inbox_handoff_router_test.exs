# Project: Unfathomably ActivityPub inbox
# File: inbox_handoff_router_test.exs
# Purpose: Prove durable insertion failures survive the Phoenix inbox route.
# Responsibilities: Retry response and synchronization suppression at the router.
# Does not deliver test activities to remote servers or run queued workers.

defmodule Pleroma.Web.ActivityPub.InboxHandoffRouterTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.Web.ActivityPub.FollowersSynchronization

  import Mock

  setup do
    clear_config([:instance, :federating], true)
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    :ok
  end

  test "the shared inbox route asks senders to retry when queue insertion fails", %{
    conn: conn
  } do
    caller = self()

    with_mocks([
      {Oban, [:passthrough],
       [
         insert: fn changeset ->
           send(caller, {:handoff, changeset.changes.args})
           {:error, :queue_unavailable}
         end,
         insert: fn changeset, _options ->
           send(caller, {:handoff, changeset.changes.args})
           {:error, :queue_unavailable}
         end
       ]},
      {FollowersSynchronization, [:passthrough],
       [
         maybe_enqueue: fn _conn, _params ->
           send(caller, :followers_synchronized)
           :ok
         end
       ]}
    ]) do
      response =
        conn
        |> assign(:valid_signature, true)
        |> assign(:valid_host_header, true)
        |> put_req_header("content-type", "application/activity+json")
        |> post("/inbox", activity())

      assert response.request_path == "/inbox"
      assert response.status == 503
      assert get_resp_header(response, "retry-after") == ["60"]
      assert_receive {:handoff, %{"op" => "incoming_ap_doc"}}
      refute_receive :followers_synchronized
    end
  end

  defp activity do
    %{
      "id" => "https://remote.example/activities/router-queue-handoff",
      "type" => "Create",
      "actor" => "https://remote.example/users/alice",
      "to" => ["https://www.w3.org/ns/activitystreams#Public"],
      "object" => %{
        "id" => "https://remote.example/objects/router-queue-handoff",
        "type" => "Note",
        "content" => "Retryable durable inbox handoff."
      }
    }
  end
end

# end of inbox_handoff_router_test.exs
