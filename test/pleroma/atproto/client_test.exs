# Unfathomably BE
# ----------------
#
# File: test/pleroma/atproto/client_test.exs
#
# Purpose:
#   Verify DID-document, PDS trust, and administrative session-recovery calls.
#
# Responsibilities:
#   - bind a resolved document to the requested DID
#   - require the standard PDS service type and an origin-only HTTPS endpoint
#   - reject path-based did:web identifiers before any request is attempted
#   - accept the empty success response from the PDS password-reset procedure
#
# This file intentionally does NOT contact a public PLC directory or PDS.

defmodule Pleroma.ATProto.ClientTest do
  use Pleroma.DataCase, async: false

  import Tesla.Mock

  alias Pleroma.ATProto.Client

  @did "did:plc:alice"

  setup do
    mock(fn env ->
      cond do
        String.starts_with?(env.url, "https://plc.directory/") ->
          json(%{
            "id" => @did,
            "alsoKnownAs" => ["at://alice.example.com"],
            "service" => [
              %{
                "id" => "#{@did}#atproto_pds",
                "type" => "AtprotoPersonalDataServer",
                "serviceEndpoint" => "https://pds.example.com"
              }
            ]
          })

        env.url == "https://public.api.bsky.app/xrpc/com.atproto.identity.resolveHandle" ->
          json(%{"did" => @did})

        true ->
          %Tesla.Env{status: 404, body: Jason.encode!(%{"error" => "NotFound"})}
      end
    end)

    :ok
  end

  test "verifies the DID document, handle backlink, and typed PDS service" do
    assert {:ok, "alice.example.com"} = Client.verified_handle(@did, "alice.example.com")
    assert {:ok, "https://pds.example.com"} = Client.pds_url(@did)
  end

  test "rejects path-based did:web identifiers" do
    assert {:error, :invalid_did_web} =
             Client.did_document("did:web:pds.example.com:user")
  end

  test "rejects a private backlink-index origin before making a request" do
    clear_config([Pleroma.ATProto, :backlink_index_url], "https://127.0.0.1")
    mock(fn _env -> flunk("private backlink-index origin must not be requested") end)

    assert {:error, :unsafe_service_url} =
             Client.get_backlinks("at://did:plc:alice/app.bsky.feed.post/post", "source")
  end

  test "refreshes a session without sending an XRPC request body" do
    mock(fn env ->
      assert env.method == :post
      assert env.url == "https://pds.example.com/xrpc/com.atproto.server.refreshSession"
      assert env.body == ""
      assert {"authorization", "Bearer refresh-token"} in env.headers

      json(%{
        "did" => @did,
        "handle" => "alice.example.com",
        "accessJwt" => "new-access-token",
        "refreshJwt" => "new-refresh-token"
      })
    end)

    assert {:ok, %{"accessJwt" => "new-access-token"}} =
             Client.refresh_session("https://pds.example.com", "refresh-token")
  end

  test "accepts the empty success response from the account password procedure" do
    mock(fn env ->
      assert env.method == :post
      assert env.url == "https://pds.example.com/xrpc/com.atproto.admin.updateAccountPassword"
      assert {"authorization", "Basic " <> Base.encode64("admin:admin-secret")} in env.headers

      assert Jason.decode!(env.body) == %{
               "did" => @did,
               "password" => "replacement-password"
             }

      %Tesla.Env{status: 200, body: ""}
    end)

    assert {:ok, %{}} =
             Client.update_account_password(
               "https://pds.example.com",
               "admin-secret",
               @did,
               "replacement-password"
             )
  end
end

# end of test/pleroma/atproto/client_test.exs
