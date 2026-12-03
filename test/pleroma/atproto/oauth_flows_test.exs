# Unfathomably BE
# File: test/pleroma/atproto/oauth_flows_test.exs
# Qualify real OAuth entrypoints with fake provider wire responses and private SQL.
# Owns response, expiry and independent-connection replay regressions, not live I/O.

defmodule Pleroma.ATProto.OAuthFlowsTest do
  use ExUnit.Case

  import Ecto.Query
  import ExUnit.CaptureLog
  import Mock
  import Pleroma.Factory
  import Tesla.Mock

  alias Ecto.Adapters.SQL.Sandbox
  alias Pleroma.ATProto.Client
  alias Pleroma.ATProto.Crypto
  alias Pleroma.ATProto.DPoP
  alias Pleroma.ATProto.OAuth
  alias Pleroma.ATProto.OAuthRequest
  alias Pleroma.Repo
  alias Pleroma.User

  @did "did:plc:abcdefghijklmnopqrstuvwx"
  @pds "https://pds.example.org"
  @issuer "https://auth.example.org"
  @token_url @issuer <> "/token"
  @handle "reader.example.org"
  @nonce "test-nonce"
  # Bound test barriers so failed workers cannot retain SQL connections forever.
  @barrier_timeout 5_000

  setup tags do
    cooldown_key = {Pleroma.HTTP.RemoteCooldown, :origins}
    previous_cooldown = :persistent_term.get(cooldown_key, :missing)
    :persistent_term.erase(cooldown_key)

    on_exit(fn ->
      if previous_cooldown == :missing,
        do: :persistent_term.erase(cooldown_key),
        else: :persistent_term.put(cooldown_key, previous_cooldown)
    end)

    unless tags[:independent_connections] do
      owner = Sandbox.start_owner!(Repo, shared: true)
      on_exit(fn -> Sandbox.stop_owner(owner) end)
    end

    {:ok, key} = DPoP.generate_key()
    counter = start_supervised!({Agent, fn -> 0 end})
    mock_http(counter)
    {:ok, key: key, counter: counter}
  end

  @tag :oauth_token_shape_baseline
  test "public refresh rejects an object-valued token type without raising", context do
    mock_http(context.counter,
      token: Map.put(token(), "token_type", %{"secret" => "fake-secret"})
    )

    assert {:error, :oauth_refresh_rejected} == refresh(context.key)
  end

  test "public refresh preserves valid tokens and the rotated nonce", context do
    assert {:ok, result} = refresh(context.key)
    assert result["access_token"] == "access-sentinel"
    assert result["refresh_token"] == "refresh-sentinel"
    assert result["authorization_dpop_nonce"] == @nonce
  end

  test "public refresh logs invalid fields without their values", context do
    mock_http(context.counter,
      token: Map.put(token(), "access_token", %{"raw" => "private-value"})
    )

    log = capture_log(fn -> assert {:error, :oauth_refresh_rejected} == refresh(context.key) end)
    assert log =~ "stage=token_refresh reason=invalid_token_fields"
    refute log =~ "private-value"
  end

  for status <- [400, 401, 403, 429, 500] do
    test "public refresh distinguishes HTTP #{status} without returning the body", context do
      mock_http(context.counter,
        token_status: unquote(status),
        token: %{"secret" => "private-body"}
      )

      log =
        capture_log(fn -> assert {:error, :oauth_refresh_rejected} == refresh(context.key) end)

      assert log =~ "stage=token_refresh reason=http_status status=#{unquote(status)}"
      refute log =~ "private-body"
    end
  end

  test "public refresh distinguishes JSON parsing from status failures", context do
    mock_http(context.counter, token_body: "<html>private-body</html>")
    log = capture_log(fn -> assert {:error, :invalid_oauth_response} == refresh(context.key) end)
    assert log =~ "stage=token_refresh reason=invalid_json"
    refute log =~ "private-body"
  end

  test "missing DPoP nonces remain rejected", context do
    mock_http(context.counter, token_headers: [{"content-type", "application/json"}])
    assert {:error, :missing_dpop_nonce} == refresh(context.key)
  end

  test "opaque transport failures cannot return credential-bearing errors", context do
    mock_http(context.counter, token_error: {:error, %{body: "private-transport-secret"}})
    log = capture_log(fn -> assert {:error, :oauth_failed} == refresh(context.key) end)
    refute log =~ "private-transport-secret"
    assert log =~ "stage=token_refresh reason=request_failed"
  end

  test "discovery locates resource HTTP failures without logging their body", context do
    mock_http(context.counter, resource_status: 403)
    log = capture_log(fn -> assert {:error, :invalid_oauth_server} == OAuth.discover(@pds) end)
    assert log =~ "stage=resource_metadata reason=http_status status=403"
  end

  test "discovery rejects JSONP media types rather than accepting a prefix", context do
    mock_http(context.counter, resource_content_type: "application/jsonp")
    assert {:error, :invalid_oauth_server} == OAuth.discover(@pds)
  end

  test "discovery accepts ordinary JSON charset parameters", context do
    mock_http(context.counter, resource_content_type: "Application/JSON; charset=utf-8")
    assert {:ok, %{issuer: @issuer}} = OAuth.discover(@pds)
  end

  for {seconds, expected} <- [{1, 1}, {59, 59}, {60, 60}, {601, 600}, {nil, 600}] do
    test "PAR lifetime #{inspect(seconds)} remains within the advertised bound", context do
      mock_http(context.counter, par_expiry: unquote(seconds))
      user = insert(:user)
      before = DateTime.utc_now()

      with_mock Client, [:passthrough], identity_mocks() do
        assert {:ok, _authorization} = OAuth.start(user, @handle)
      end

      request = Repo.get_by!(OAuthRequest, user_id: user.id)
      remaining = DateTime.diff(request.expires_at, before, :millisecond)
      assert remaining >= unquote(expected) * 1_000
      assert remaining < (unquote(expected) + 5) * 1_000
    end
  end

  for expiry <- [0, -1, true, "30", %{}] do
    test "malformed PAR expiry #{inspect(expiry)} creates no pending request", context do
      mock_http(context.counter, par_expiry: unquote(Macro.escape(expiry)))
      user = insert(:user)

      with_mock Client, [:passthrough], identity_mocks() do
        assert {:error, :oauth_authorization_rejected} == OAuth.start(user, @handle)
      end

      refute Repo.get_by(OAuthRequest, user_id: user.id)
    end
  end

  test "a valid callback consumes state before exchange and cannot be replayed", context do
    request = request_fixture(context.key)
    params = callback_params(request)

    with_mock Client, [:passthrough], identity_mocks() do
      assert {:ok, result} = OAuth.finish(params)
      assert result.did == @did
      assert result.access_token == "access-sentinel"
      assert {:error, :oauth_request_not_found} == OAuth.finish(params)
    end

    refute Repo.get(OAuthRequest, request.state)
    assert Agent.get(context.counter, & &1) == 1
  end

  test "token claim failures are not misreported as missing callback state", context do
    request = request_fixture(context.key)
    mock_http(context.counter, token: Map.delete(token(), "access_token"))
    assert {:error, :oauth_identity_mismatch} == OAuth.finish(callback_params(request))
    refute Repo.get(OAuthRequest, request.state)
  end

  test "wrong issuers preserve state and never exchange a code", context do
    request = request_fixture(context.key)
    params = Map.put(callback_params(request), "iss", "https://wrong.example.org")
    assert {:error, :oauth_identity_mismatch} == OAuth.finish(params)
    assert Repo.get(OAuthRequest, request.state)
    assert Agent.get(context.counter, & &1) == 0
  end

  test "expired callbacks have a finite cause and perform no token exchange", context do
    request = request_fixture(context.key, expires_at: DateTime.add(DateTime.utc_now(), -1))

    log =
      capture_log(fn ->
        assert {:error, :oauth_identity_mismatch} == OAuth.finish(callback_params(request))
      end)

    assert log =~ "stage=callback reason=request_expired"
    assert Agent.get(context.counter, & &1) == 0
  end

  @tag :independent_connections
  test "two independent SQL connections can claim state only once", context do
    {user_id, request} =
      Sandbox.unboxed_run(Repo, fn ->
        user = insert(:user)
        {user.id, request_fixture(context.key, user: user)}
      end)

    on_exit(fn ->
      Sandbox.unboxed_run(Repo, fn ->
        OAuthRequest |> where(user_id: ^user_id) |> Repo.delete_all()
        User |> where(id: ^user_id) |> Repo.delete_all()
      end)
    end)

    parent = self()

    with_mock Client, [:passthrough], identity_mocks() do
      tasks =
        for _index <- 1..2 do
          Task.async(fn ->
            Sandbox.unboxed_run(Repo, fn ->
              mock_http(context.counter)
              %{rows: [[backend]]} = Repo.query!("SELECT pg_backend_pid()")
              send(parent, {:ready, self(), backend})

              receive do
                :claim -> OAuth.finish(callback_params(request))
              after
                @barrier_timeout -> {:error, :harness_timeout}
              end
            end)
          end)
        end

      assert_receive {:ready, first, first_backend}, @barrier_timeout
      assert_receive {:ready, second, second_backend}, @barrier_timeout
      refute first_backend == second_backend
      send(first, :claim)
      send(second, :claim)
      results = Enum.map(tasks, &Task.await(&1, @barrier_timeout))
      assert Enum.count(results, &match?({:ok, _}, &1)) == 1
      assert Enum.count(results, &(&1 == {:error, :oauth_request_not_found})) == 1
    end

    assert Agent.get(context.counter, & &1) == 1
  end

  defp refresh(key), do: OAuth.refresh(@token_url, "old-refresh", key, @nonce, fn _ -> :ok end)

  defp token do
    %{
      "token_type" => "DPoP",
      "access_token" => "access-sentinel",
      "refresh_token" => "refresh-sentinel",
      "scope" => OAuth.client_metadata()["scope"],
      "sub" => @did
    }
  end

  defp identity_mocks do
    [
      resolve_handle: fn @handle -> {:ok, %{"did" => @did}} end,
      pds_url: fn @did -> {:ok, @pds} end,
      verified_handle: fn @did, @handle -> {:ok, @handle} end
    ]
  end

  defp request_fixture(key, options \\ []) do
    user = Keyword.get_lazy(options, :user, fn -> insert(:user) end)
    {:ok, verifier} = Crypto.encrypt("verifier-sentinel")
    {:ok, private_key} = Crypto.encrypt(key)

    %OAuthRequest{}
    |> OAuthRequest.changeset(%{
      state: Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false),
      user_id: user.id,
      did: @did,
      handle: @handle,
      pds_url: @pds,
      issuer: @issuer,
      authorization_endpoint: @issuer <> "/authorize",
      token_endpoint: @token_url,
      scope: OAuth.client_metadata()["scope"],
      pkce_verifier_ciphertext: verifier,
      dpop_key_ciphertext: private_key,
      authorization_dpop_nonce: @nonce,
      expires_at: Keyword.get(options, :expires_at, DateTime.add(DateTime.utc_now(), 600))
    })
    |> Repo.insert!()
  end

  defp callback_params(request),
    do: %{"state" => request.state, "iss" => @issuer, "code" => "code-sentinel"}

  defp mock_http(counter, options \\ []) do
    mock(fn env ->
      case {env.method, env.url} do
        {:post, @token_url} ->
          Agent.update(counter, &(&1 + 1))

          token_response(options)

        {:get, @pds <> "/.well-known/oauth-protected-resource"} ->
          %Tesla.Env{
            status: Keyword.get(options, :resource_status, 200),
            headers: [
              {"content-type", Keyword.get(options, :resource_content_type, "application/json")}
            ],
            body: Jason.encode!(%{"authorization_servers" => [@issuer]})
          }

        {:get, @issuer <> "/.well-known/oauth-authorization-server"} ->
          %Tesla.Env{status: 200, headers: headers(), body: Jason.encode!(server_metadata())}

        {:post, @issuer <> "/par"} ->
          %Tesla.Env{
            status: 201,
            headers: headers(),
            body:
              Jason.encode!(%{
                "request_uri" => "urn:ietf:params:oauth:request_uri:fixture",
                "expires_in" => Keyword.get(options, :par_expiry, 600)
              })
          }

        _request ->
          flunk("Unexpected mocked OAuth operation")
      end
    end)
  end

  defp token_response(options) do
    Keyword.get_lazy(options, :token_error, fn ->
      %Tesla.Env{
        status: Keyword.get(options, :token_status, 200),
        headers: Keyword.get(options, :token_headers, headers()),
        body: token_body(options)
      }
    end)
  end

  defp token_body(options) do
    Keyword.get_lazy(options, :token_body, fn ->
      Jason.encode!(Keyword.get(options, :token, token()))
    end)
  end

  defp headers, do: [{"content-type", "application/json"}, {"dpop-nonce", @nonce}]

  defp server_metadata do
    %{
      "issuer" => @issuer,
      "response_types_supported" => ["code"],
      "grant_types_supported" => ["authorization_code", "refresh_token"],
      "code_challenge_methods_supported" => ["S256"],
      "token_endpoint_auth_methods_supported" => ["none"],
      "scopes_supported" => ["atproto"],
      "authorization_response_iss_parameter_supported" => true,
      "require_pushed_authorization_requests" => true,
      "client_id_metadata_document_supported" => true,
      "dpop_signing_alg_values_supported" => ["ES256"],
      "authorization_endpoint" => @issuer <> "/authorize",
      "token_endpoint" => @token_url,
      "pushed_authorization_request_endpoint" => @issuer <> "/par"
    }
  end
end

# end of test/pleroma/atproto/oauth_flows_test.exs
