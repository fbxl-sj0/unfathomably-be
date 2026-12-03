# Unfathomably safe_ueberauth_test.exs
# Exercise the pinned Ueberauth runtime with signed cookies and a local strategy.
# No provider HTTP requests, credentials or production identities are created.
defmodule Pleroma.Web.Plugs.SafeUeberauthTest do
  defmodule Strategy do
    use Ueberauth.Strategy

    def handle_request!(conn) do
      failure!()

      query =
        URI.encode_query(%{
          "state" => conn.private[:ueberauth_state_param],
          "redirect_uri" => callback_url(conn)
        })

      redirect!(conn, "https://provider.example/authorize?" <> query)
    end

    def handle_callback!(conn) do
      failure!()
      conn
    end

    def uid(_conn), do: "provider-user"
    def credentials(_conn), do: %Ueberauth.Auth.Credentials{token: "PRIVATE-PROVIDER-TOKEN"}

    defp failure! do
      case Process.get(:safe_ueberauth_test_failure) do
        :raise -> raise "PRIVATE-PROVIDER-TOKEN"
        :throw -> throw("PRIVATE-PROVIDER-TOKEN")
        :exit -> exit("PRIVATE-PROVIDER-TOKEN")
        _ -> :ok
      end
    end
  end

  use Pleroma.Web.ConnCase, async: false
  import ExUnit.CaptureLog

  alias Pleroma.Web.OAuth.ProviderState
  alias Pleroma.Web.Plugs.SafeUeberauth

  @context_key "unfathomably.oauth_provider_context"

  setup do
    previous = Application.get_env(:ueberauth, Ueberauth)

    Application.put_env(:ueberauth, Ueberauth,
      base_path: "/oauth",
      providers: [qa: {__MODULE__.Strategy, [callback_params: ["state"]]}]
    )

    on_exit(fn ->
      if previous == nil,
        do: Application.delete_env(:ueberauth, Ueberauth),
        else: Application.put_env(:ueberauth, Ueberauth, previous)
    end)

    %{routes: SafeUeberauth.init([])}
  end

  defp session_conn(path, params, previous \\ nil) do
    conn = Plug.Test.conn(:get, path, params)
    conn = if previous, do: Plug.Test.recycle_cookies(conn, previous), else: conn

    conn
    |> Map.put(:secret_key_base, String.duplicate("s", 64))
    |> Plug.Session.call(
      Plug.Session.init(store: :cookie, key: "_uf_oauth_test", signing_salt: "provider-test")
    )
    |> fetch_session()
  end

  defp start(routes) do
    attrs = %{
      "client_id" => "native-app",
      "redirect_uri" => "https://client.example/callback",
      "scope" => "read",
      "state" => "native-opaque-state"
    }

    {:ok, params} = ProviderState.prepare(attrs)
    request = SafeUeberauth.call(session_conn("/oauth/qa", params), routes)
    [location] = get_resp_header(request, "location")
    {request, URI.decode_query(URI.parse(location).query), attrs}
  end

  test "separates native context and provider nonce using real signed cookies", %{routes: routes} do
    {request, query, attrs} = start(routes)
    assert request.status == 302
    refute query["state"] == attrs["state"]
    refute query["redirect_uri"] =~ "state="
    refute query["redirect_uri"] =~ "native-app"
    assert URI.parse(query["redirect_uri"]).path == "/oauth/qa/callback"

    callback =
      SafeUeberauth.call(
        session_conn(
          "/oauth/qa/callback",
          %{"state" => query["state"], "code" => "private-code"},
          request
        ),
        routes
      )

    refute callback.assigns[:ueberauth_failure]
    assert callback.assigns.ueberauth_auth.uid == "provider-user"
    assert callback.assigns.oauth_provider_context == attrs

    assert {:ok, ^attrs} =
             ProviderState.callback_parameters(
               callback.params,
               callback.assigns.oauth_provider_context
             )

    sent = send_resp(callback, 200, "done")
    assert get_session(sent, @context_key) == nil
  end

  test "matching nonce without Ueberauth CSRF cookie is not sufficient", %{routes: routes} do
    {request, query, _attrs} = start(routes)
    callback = session_conn("/oauth/qa/callback", %{"state" => query["state"]}, request)

    callback = %{
      callback
      | req_cookies: Map.delete(callback.req_cookies, "ueberauth.state_param"),
        cookies: Map.delete(callback.cookies, "ueberauth.state_param")
    }

    result = SafeUeberauth.call(callback, routes)
    assert result.assigns[:ueberauth_failure]
    refute result.assigns[:ueberauth_auth]
  end

  for variant <- [:wrong_nonce, :expired, :wrong_provider, :malformed_nonce] do
    @variant variant
    test "rejects #{@variant} context without granting identity", %{routes: routes} do
      {request, query, _attrs} = start(routes)
      conn = session_conn("/oauth/qa/callback", %{"state" => query["state"]}, request)
      record = get_session(conn, @context_key)

      conn =
        case @variant do
          :wrong_nonce ->
            %{conn | params: Map.put(conn.params, "state", "wrong")}

          :malformed_nonce ->
            %{conn | params: Map.put(conn.params, "state", [])}

          :expired ->
            put_session(
              conn,
              @context_key,
              Map.put(record, "issued_at", System.system_time(:second) - 901)
            )

          :wrong_provider ->
            put_session(conn, @context_key, Map.put(record, "provider", "other"))
        end

      result = SafeUeberauth.call(conn, routes)
      assert result.assigns[:ueberauth_failure]
      refute result.assigns[:ueberauth_auth]
    end
  end

  for mode <- [:raise, :throw, :exit], phase <- [:request, :callback] do
    @mode mode
    @phase phase
    test "contains #{@mode} in #{@phase} without printing secrets", %{routes: routes} do
      {request, query, _attrs} = start(routes)

      conn =
        if @phase == :callback,
          do: session_conn("/oauth/qa/callback", %{"state" => query["state"]}, request),
          else: session_conn("/oauth/qa", %{})

      Process.put(:safe_ueberauth_test_failure, @mode)
      parent = self()
      log = capture_log(fn -> send(parent, {:result, SafeUeberauth.call(conn, routes)}) end)
      assert_receive {:result, result}
      assert result.assigns[:ueberauth_failure]
      refute result.assigns[:ueberauth_auth]
      refute log =~ "PRIVATE-PROVIDER-TOKEN"
      assert log =~ "OAuth provider execution failed: provider_"
    end
  end

  test "unmatched routes pass through without provider work", %{routes: routes} do
    conn = session_conn("/other", %{})
    assert SafeUeberauth.call(conn, routes) == conn
  end
end

# end of safe_ueberauth_test.exs
