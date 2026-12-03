# Unfathomably BE - http_signature_discovery_test.exs
# Tests unavailable-key actor discovery against the configured access policy.
# Does not contact peers or replace cryptographic signature verification tests.

defmodule Pleroma.Web.Plugs.HTTPSignatureDiscoveryTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.Web.Plugs.HTTPSignaturePlug

  import Phoenix.Controller, only: [put_format: 2]
  import Plug.Conn

  setup do
    clear_config([:activitypub, :authorized_fetch_mode_exceptions], [])
    clear_config([:instance, :rejected_instances], [])
    :ok
  end

  test "public actor discovery does not depend on an unavailable requester key" do
    for mode <- [:disabled, "disabled", false], method <- [:get, :head] do
      clear_config([:activitypub, :authorized_fetch_mode], mode)
      conn = unavailable_key_conn(method, "/users/alice") |> HTTPSignaturePlug.call(%{})

      refute conn.halted
      refute conn.assigns.valid_signature
      refute conn.assigns[:authorized_fetch_redacted]
    end
  end

  test "essential actor discovery stays redacted and uncacheable" do
    for mode <- [:essential, "essential"],
        path <- ["/users/alice", "/relay", "/internal/fetch"] do
      clear_config([:activitypub, :authorized_fetch_mode], mode)
      conn = unavailable_key_conn(:get, path) |> HTTPSignaturePlug.call(%{})

      refute conn.halted
      refute conn.assigns.valid_signature
      assert conn.assigns.authorized_fetch_redacted
      assert get_resp_header(conn, "cache-control") == ["private, no-store"]
      assert get_resp_header(conn, "vary") == ["Accept, Authorization, Signature"]
    end
  end

  test "strict mode still requires a verifiable signing key for actor discovery" do
    for mode <- [true, :strict, "strict"] do
      clear_config([:activitypub, :authorized_fetch_mode], mode)
      conn = unavailable_key_conn(:get, "/users/alice") |> HTTPSignaturePlug.call(%{})

      assert conn.halted
      assert conn.status == 503
      refute conn.assigns.valid_signature
    end
  end

  test "discovery fallback cannot admit writes, posts or collections" do
    for mode <- [:disabled, :essential],
        {method, path} <- [
          {:post, "/inbox"},
          {:post, "/users/alice"},
          {:get, "/objects/private-object"},
          {:get, "/users/alice/outbox"},
          {:get, "/users/alice/followers"}
        ] do
      clear_config([:activitypub, :authorized_fetch_mode], mode)
      conn = unavailable_key_conn(method, path) |> HTTPSignaturePlug.call(%{})

      assert conn.halted
      assert conn.status == 503
    end
  end

  test "malformed signatures do not use the unavailable-key fallback" do
    clear_config([:activitypub, :authorized_fetch_mode], :essential)

    conn =
      unavailable_key_conn(:get, "/users/alice")
      |> assign(:signature_error, :malformed_signature)
      |> HTTPSignaturePlug.call(%{})

    assert conn.halted
    assert conn.status == 400
  end

  test "essential discovery still applies configured domain rejection" do
    clear_config([:activitypub, :authorized_fetch_mode], :essential)
    clear_config([:instance, :rejected_instances], ["remote.example"])

    conn = unavailable_key_conn(:get, "/users/alice") |> HTTPSignaturePlug.call(%{})

    assert conn.halted
    assert conn.status == 401
  end

  defp unavailable_key_conn(method, path) do
    build_conn(method, path)
    |> put_format("activity+json")
    |> assign(:valid_signature, false)
    |> assign(:signature_error, :key_unavailable)
    |> assign(:actor_id, "https://remote.example/users/alice")
  end
end

# end of http_signature_discovery_test.exs
