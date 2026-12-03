# Unfathomably safe_ueberauth.ex
# Purpose: Keep external strategy failures and native client context confined.
# Owns exception containment and nonce-bound signed-session handoff across HA.
# Does not implement provider HTTP, credentials, identity checks or OAuth grants.
defmodule Pleroma.Web.Plugs.SafeUeberauth do
  @behaviour Plug
  import Plug.Conn
  require Logger

  alias Pleroma.Web.OAuth.ProviderState

  @context_key "unfathomably.oauth_provider_context"
  # A fifteen-minute interactive window bounds stale login context. The actual
  # provider authorization code and Ueberauth's CSRF cookie remain independent.
  @maximum_context_age 15 * 60

  @impl Plug
  def init(options), do: Ueberauth.init(options)

  @impl Plug
  def call(conn, routes) do
    case matching_route(conn, routes) do
      {key, {module, :run_request, options}} -> request(conn, routes, key, module, options)
      {key, {module, :run_callback, options}} -> callback(conn, routes, key, module, options)
      _ -> Ueberauth.call(conn, routes)
    end
  rescue
    error -> contain_failure(failure_connection(conn, error), :provider_exception)
  catch
    :throw, _reason -> contain_failure(conn, :provider_throw)
    :exit, _reason -> contain_failure(conn, :provider_exit)
  end

  defp request(conn, routes, key, module, options) do
    conn = conn |> fetch_query_params() |> fetch_session() |> delete_session(@context_key)

    case ProviderState.request_context(conn.params) do
      {:ok, context} ->
        # Strategies commonly send their redirect immediately. Persist before
        # Plug.Session writes its signed cookie, not after send_resp has run.
        conn =
          register_before_send(conn, fn response ->
            case response.private[:ueberauth_state_param] do
              nonce when is_binary(nonce) ->
                put_session(response, @context_key, %{
                  "provider" => to_string(options.strategy_name),
                  "nonce" => nonce,
                  "parameters" => context,
                  "issued_at" => System.system_time(:second)
                })

              _ ->
                response
            end
          end)

        Ueberauth.call(conn, native_routes(routes, key, module, :run_request, options))

      :none ->
        Ueberauth.call(conn, routes)

      {:error, _reason} ->
        contain_failure(conn, :invalid_provider_context)
    end
  end

  defp callback(conn, routes, key, module, options) do
    conn = conn |> fetch_query_params() |> fetch_session()
    context = get_session(conn, @context_key)
    conn = register_before_send(conn, &delete_session(&1, @context_key))

    case context do
      nil ->
        Ueberauth.call(conn, routes)

      _ ->
        with {:ok, parameters} <-
               current_context(context, options.strategy_name, conn.params["state"]) do
          # Keep the provider nonce untouched for the real library's CSRF
          # verification. Native client state is restored only from our cookie.
          conn
          |> Ueberauth.call(native_routes(routes, key, module, :run_callback, options))
          |> assign(:oauth_provider_context, parameters)
        else
          _ -> contain_failure(conn, :invalid_provider_context)
        end
    end
  end

  defp current_context(
         %{
           "provider" => provider,
           "nonce" => nonce,
           "parameters" => parameters,
           "issued_at" => issued_at
         },
         strategy,
         returned_nonce
       )
       when is_binary(nonce) and is_binary(returned_nonce) and is_integer(issued_at) and
              is_map(parameters) do
    age = System.system_time(:second) - issued_at

    if provider == to_string(strategy) and age in 0..@maximum_context_age and
         Plug.Crypto.secure_compare(nonce, returned_nonce) do
      ProviderState.validate(parameters)
    else
      {:error, :invalid_provider_context}
    end
  end

  defp current_context(_context, _strategy, _nonce), do: {:error, :invalid_provider_context}

  defp native_routes(routes, key, module, phase, options) do
    # "state" is the provider's CSRF nonce. Putting native JSON in redirect_uri
    # collides with it and may change an exactly registered callback URI.
    options = %{
      options
      | callback_params: Enum.reject(options.callback_params || [], &(&1 in ["state", :state]))
    }

    List.keyreplace(routes, key, 0, {key, {module, phase, options}})
  end

  defp matching_route(conn, routes) do
    prefix = Path.join(["/" | conn.script_name])
    path = Path.relative_to(conn.request_path, prefix)
    path = if String.starts_with?(path, "/"), do: path, else: "/" <> path
    List.keyfind(routes, {path, conn.method}, 0)
  end

  defp failure_connection(_conn, %Plug.Conn.WrapperError{conn: %Plug.Conn{} = wrapped}),
    do: wrapped

  defp failure_connection(conn, _error), do: conn

  defp contain_failure(conn, kind) do
    # Do not format exceptions, stack arguments, provider URLs, bodies or
    # connection assigns: every one of those can carry authentication secrets.
    Logger.warning("OAuth provider execution failed: #{kind}")

    conn =
      conn
      |> Map.update!(:assigns, &Map.delete(&1, :ueberauth_auth))
      |> assign(:ueberauth_failure, %{errors: []})

    if conn.state in [:sent, :chunked, :file] do
      halt(conn)
    else
      conn |> fetch_session() |> delete_session(@context_key)
    end
  end
end

# end of safe_ueberauth.ex
