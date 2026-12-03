# Unfathomably BE: managed AT Protocol handle proofs
#
# File: atproto_well_known_controller_test.exs
#
# Verify that wildcard handle hosts expose only locally managed DID bindings.
# These tests do not contact a PDS or any public AT Protocol service.

defmodule Pleroma.Web.ATProtoWellKnownControllerTest do
  use Pleroma.Web.ConnCase, async: false

  import Pleroma.Factory

  alias Pleroma.ATProto.Link
  alias Pleroma.Repo

  @did "did:plc:ewvi7nxzyoun6zhxrhs64oiz"
  @handle "alice.social.example"

  setup do
    clear_config([Pleroma.ATProto, :local_handle_domain], "social.example")

    user = insert(:user)

    link =
      Repo.insert!(%Link{
        user_id: user.id,
        did: @did,
        handle: @handle,
        pds_url: "https://pds.example",
        access_token_ciphertext: "encrypted-access-token",
        refresh_token_ciphertext: "encrypted-refresh-token",
        session_updated_at: DateTime.utc_now(),
        managed: true,
        auth_method: "password"
      })

    %{link: link}
  end

  test "returns the managed DID for the exact handle host", %{conn: conn} do
    conn = conn |> Map.put(:host, @handle) |> get("/.well-known/atproto-did")

    assert response(conn, 200) == @did
    assert get_resp_header(conn, "content-type") == ["text/plain; charset=utf-8"]
    assert get_resp_header(conn, "cache-control") == ["public, max-age=300"]
  end

  test "does not assert externally managed links", %{conn: conn, link: link} do
    link |> Ecto.Changeset.change(managed: false) |> Repo.update!()

    conn = conn |> Map.put(:host, @handle) |> get("/.well-known/atproto-did")

    assert response(conn, 404) == ""
  end

  test "does not answer for a different handle domain", %{conn: conn} do
    conn = conn |> Map.put(:host, "alice.unrelated.example") |> get("/.well-known/atproto-did")

    assert response(conn, 404) == ""
  end
end

# end of atproto_well_known_controller_test.exs
