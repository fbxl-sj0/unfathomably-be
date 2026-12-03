# Unfathomably BE
# ----------------
#
# File: atproto/oauth.ex
#
# Purpose:
#   Implement the server-side AT Protocol OAuth authorization flow.
#
# Responsibilities:
#   - resolve and bind the expected DID, handle, PDS, and authorization server
#   - validate protected-resource and authorization-server metadata
#   - use PAR, PKCE, and a per-session DPoP key
#   - consume one-use callback state and exchange authorization codes
#   - refresh DPoP-bound OAuth sessions
#   - validate token response shapes and retain secret-free failure stages
#
# This file intentionally does NOT implement a firehose, retain account
# passwords, expose tokens to browsers, or grant account-management/DM access.

defmodule Pleroma.ATProto.OAuth do
  import Ecto.Query

  alias Pleroma.ATProto.Client
  alias Pleroma.ATProto.Crypto
  alias Pleroma.ATProto.DPoP
  alias Pleroma.ATProto.OAuth.Diagnostics
  alias Pleroma.ATProto.OAuth.Token
  alias Pleroma.ATProto.OAuthRequest
  alias Pleroma.ATProto.URL
  alias Pleroma.Config
  alias Pleroma.HTTP
  alias Pleroma.Repo
  alias Pleroma.User

  @maximum_metadata_bytes 1_048_576
  @maximum_token_bytes 16_384
  @request_lifetime_seconds 600
  @default_scope Enum.join(
                   [
                     "atproto",
                     "repo:app.bsky.feed.post",
                     "repo:app.bsky.feed.like",
                     "repo:app.bsky.feed.repost",
                     "repo:app.bsky.graph.follow",
                     "blob:image/*",
                     "blob:video/*"
                   ],
                   " "
                 )

  @doc "Returns the public metadata document fetched by authorization servers."
  def client_metadata do
    %{
      "client_id" => client_id(),
      "client_name" => "Unfathomably",
      "client_uri" => external_origin(),
      "application_type" => "web",
      "grant_types" => ["authorization_code", "refresh_token"],
      "scope" => scope(),
      "response_types" => ["code"],
      "redirect_uris" => [redirect_uri()],
      "token_endpoint_auth_method" => "none",
      "dpop_bound_access_tokens" => true
    }
  end

  @doc "Starts a bounded OAuth authorization for one local user."
  def start(%User{local: true} = user, identifier) when is_binary(identifier) do
    identifier = identifier |> String.trim() |> String.trim_leading("@") |> String.downcase()

    with :ok <- active_owner(user.id, false),
         {:ok, %{did: did, handle: handle}} <- resolve_identity(identifier),
         {:ok, pds_url} <- Client.pds_url(did),
         {:ok, metadata} <- discover(pds_url),
         {:ok, key_json} <- DPoP.generate_key(),
         verifier <- random_token(48),
         challenge <-
           verifier |> then(&:crypto.hash(:sha256, &1)) |> Base.url_encode64(padding: false),
         state <- random_token(32),
         {:ok, verifier_ciphertext} <- Crypto.encrypt(verifier),
         {:ok, key_ciphertext} <- Crypto.encrypt(key_json),
         {:ok, request_uri, expires_in, authorization_nonce} <-
           pushed_authorization_request(
             metadata,
             identifier,
             state,
             challenge,
             key_json
           ),
         {:ok, _request} <-
           persist_request(%{
             state: state,
             user_id: user.id,
             did: did,
             handle: handle,
             pds_url: pds_url,
             issuer: metadata.issuer,
             authorization_endpoint: metadata.authorization_endpoint,
             token_endpoint: metadata.token_endpoint,
             scope: scope(),
             pkce_verifier_ciphertext: verifier_ciphertext,
             dpop_key_ciphertext: key_ciphertext,
             authorization_dpop_nonce: authorization_nonce,
             expires_at: DateTime.add(DateTime.utc_now(), expires_in, :second)
           }) do
      query = URI.encode_query(%{"client_id" => client_id(), "request_uri" => request_uri})
      {:ok, %{authorization_url: metadata.authorization_endpoint <> "?" <> query}}
    else
      _error = error -> normalize_error(error)
    end
  end

  def start(_user, _identifier), do: {:error, :invalid_identifier}

  @doc "Consumes an OAuth callback and returns encrypted-link input material."
  def finish(%{"state" => state, "code" => code, "iss" => issuer})
      when is_binary(state) and is_binary(code) and is_binary(issuer) and
             byte_size(state) <= 128 and byte_size(code) <= 4_096 and
             byte_size(issuer) <= 2_048 do
    with {:ok, request} <- consume_request(state, issuer),
         {:ok, verifier} <- Crypto.decrypt(request.pkce_verifier_ciphertext),
         {:ok, key_json} <- Crypto.decrypt(request.dpop_key_ciphertext),
         {:ok, token} <- exchange_code(request, code, verifier, key_json),
         :ok <- validate_token(token, :token_exchange, request.scope, request.did),
         expected_pds_url = request.pds_url,
         {:ok, ^expected_pds_url} <- Client.pds_url(request.did),
         {:ok, metadata} <- discover(request.pds_url),
         true <- secure_equal?(metadata.issuer, request.issuer),
         {:ok, handle} <- Client.verified_handle(request.did, request.handle) do
      {:ok,
       %{
         user_id: request.user_id,
         request_state: request.state,
         did: request.did,
         handle: handle,
         pds_url: request.pds_url,
         access_token: token["access_token"],
         refresh_token: token["refresh_token"],
         scope: token["scope"],
         issuer: request.issuer,
         token_endpoint: request.token_endpoint,
         dpop_key: key_json,
         authorization_dpop_nonce: token["authorization_dpop_nonce"]
       }}
    else
      false ->
        Diagnostics.record(:callback, :issuer_mismatch)
        {:error, :oauth_identity_mismatch}

      error ->
        normalize_error(error)
    end
  end

  def finish(%{"state" => state, "error" => _error}) when is_binary(state) do
    OAuthRequest |> where(state: ^state) |> Repo.delete_all()
    {:error, :oauth_denied}
  end

  def finish(_params), do: {:error, :invalid_oauth_callback}

  @doc "Refreshes one OAuth session using its existing DPoP key."
  def refresh(token_endpoint, refresh_token, key_json, nonce, nonce_callback)
      when is_binary(token_endpoint) and is_binary(refresh_token) and
             is_binary(key_json) and is_function(nonce_callback, 1) do
    form =
      URI.encode_query(%{
        "grant_type" => "refresh_token",
        "refresh_token" => refresh_token,
        "client_id" => client_id()
      })

    with true <- byte_size(refresh_token) in 1..@maximum_token_bytes,
         {:ok, response, response_nonce} <-
           http_response(
             DPoP.request(
               :post,
               token_endpoint,
               form,
               form_headers(),
               nil,
               key_json,
               nonce,
               nonce_callback,
               request_options()
             ),
             :token_refresh
           ),
         {:ok, token} <- decode_response(response.body, :token_refresh),
         :ok <- validate_token(token, :token_refresh, scope()) do
      {:ok,
       token
       |> Map.put("authorization_dpop_nonce", response_nonce)}
    else
      false ->
        Diagnostics.record(:token_refresh, :invalid_token_fields)
        {:error, :oauth_refresh_rejected}

      error ->
        normalize_error(error)
    end
  end

  @doc "Discovers and validates the authorization authority for a PDS."
  def discover(pds_url) when is_binary(pds_url) do
    with {:ok, issuer} <- resource_issuer(pds_url),
         {:ok, authorization_server} <-
           fetch_metadata(issuer <> "/.well-known/oauth-authorization-server", :server_metadata),
         {:ok, metadata} <- authorization_metadata(authorization_server, issuer) do
      {:ok, metadata}
    else
      _error -> {:error, :invalid_oauth_server}
    end
  end

  def discover(_pds_url), do: {:error, :invalid_oauth_server}

  defp resource_issuer(pds_url) do
    with {:ok, resource} <-
           fetch_metadata(pds_url <> "/.well-known/oauth-protected-resource", :resource_metadata),
         [issuer] <- resource["authorization_servers"],
         {:ok, issuer} <- URL.normalize_origin(issuer) do
      {:ok, issuer}
    else
      {:error, :invalid_oauth_metadata} = error -> error
      _error -> metadata_failure(:resource_metadata, :invalid_metadata)
    end
  end

  defp authorization_metadata(authorization_server, issuer) do
    with true <- authorization_server["issuer"] == issuer,
         true <- authorization_server["issuer"] == issuer,
         true <- "code" in List.wrap(authorization_server["response_types_supported"]),
         true <-
           Enum.all?(["authorization_code", "refresh_token"], fn grant ->
             grant in List.wrap(authorization_server["grant_types_supported"])
           end),
         true <- "S256" in List.wrap(authorization_server["code_challenge_methods_supported"]),
         true <-
           "none" in List.wrap(authorization_server["token_endpoint_auth_methods_supported"]),
         true <- "atproto" in List.wrap(authorization_server["scopes_supported"]),
         true <- authorization_server["authorization_response_iss_parameter_supported"] == true,
         true <- authorization_server["require_pushed_authorization_requests"] == true,
         true <- authorization_server["client_id_metadata_document_supported"] == true,
         true <- "ES256" in List.wrap(authorization_server["dpop_signing_alg_values_supported"]),
         {:ok, authorization_endpoint} <-
           safe_endpoint(authorization_server["authorization_endpoint"]),
         {:ok, token_endpoint} <- safe_endpoint(authorization_server["token_endpoint"]),
         {:ok, par_endpoint} <-
           safe_endpoint(authorization_server["pushed_authorization_request_endpoint"]) do
      {:ok,
       %{
         issuer: issuer,
         authorization_endpoint: authorization_endpoint,
         token_endpoint: token_endpoint,
         par_endpoint: par_endpoint
       }}
    else
      {:error, :unsafe_oauth_endpoint} -> metadata_failure(:server_metadata, :unsafe_endpoint)
      _error -> metadata_failure(:server_metadata, :invalid_metadata)
    end
  end

  defp pushed_authorization_request(metadata, login_hint, state, challenge, key_json) do
    form =
      URI.encode_query(%{
        "client_id" => client_id(),
        "response_type" => "code",
        "redirect_uri" => redirect_uri(),
        "scope" => scope(),
        "state" => state,
        "code_challenge" => challenge,
        "code_challenge_method" => "S256",
        "login_hint" => login_hint
      })

    with {:ok, response, nonce} <-
           http_response(
             DPoP.request(
               :post,
               metadata.par_endpoint,
               form,
               form_headers(),
               nil,
               key_json,
               nil,
               fn _nonce -> :ok end,
               request_options()
             ),
             :authorization
           ),
         {:ok, data} <- decode_response(response.body, :authorization),
         request_uri when is_binary(request_uri) <- data["request_uri"],
         true <- byte_size(request_uri) in 1..2_048,
         {:ok, expires_in} <- authorization_lifetime(data["expires_in"]) do
      {:ok, request_uri, expires_in, nonce}
    else
      {:error, _reason} = error -> normalize_error(error)
      _error -> authorization_failure()
    end
  end

  defp exchange_code(request, code, verifier, key_json) do
    form =
      URI.encode_query(%{
        "grant_type" => "authorization_code",
        "code" => code,
        "redirect_uri" => redirect_uri(),
        "client_id" => client_id(),
        "code_verifier" => verifier
      })

    with {:ok, response, nonce} <-
           http_response(
             DPoP.request(
               :post,
               request.token_endpoint,
               form,
               form_headers(),
               nil,
               key_json,
               request.authorization_dpop_nonce,
               fn _nonce -> :ok end,
               request_options()
             ),
             :token_exchange
           ),
         {:ok, token} <- decode_response(response.body, :token_exchange) do
      {:ok, Map.put(token, "authorization_dpop_nonce", nonce)}
    else
      error -> normalize_error(error)
    end
  end

  defp resolve_identity("did:" <> _rest = did) do
    with {:ok, document} <- Client.did_document(did),
         handle when is_binary(handle) <-
           document
           |> Map.get("alsoKnownAs", [])
           |> List.wrap()
           |> Enum.find_value(fn
             "at://" <> handle -> handle
             _alias -> nil
           end),
         {:ok, handle} <- Client.verified_handle(did, handle) do
      {:ok, %{did: did, handle: handle}}
    else
      _error -> {:error, :identity_not_found}
    end
  end

  defp resolve_identity(handle) do
    with {:ok, %{"did" => did}} <- Client.resolve_handle(handle),
         {:ok, handle} <- Client.verified_handle(did, handle) do
      {:ok, %{did: did, handle: handle}}
    else
      _error -> {:error, :identity_not_found}
    end
  end

  defp persist_request(attrs) do
    Repo.transaction(fn ->
      case active_owner(attrs.user_id, true) do
        :ok -> :ok
        {:error, reason} -> Repo.rollback(reason)
      end

      now = DateTime.utc_now()

      OAuthRequest
      |> where([request], request.expires_at <= ^now or request.user_id == ^attrs.user_id)
      |> Repo.delete_all()

      case %OAuthRequest{} |> OAuthRequest.changeset(attrs) |> Repo.insert() do
        {:ok, request} -> request
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
  end

  defp fetch_metadata(url, stage) do
    with :ok <- metadata_url(url, stage),
         {:ok, %{body: body, headers: headers}, _nonce} <-
           http_response(
             HTTP.get(url, [{"accept", "application/json"}], request_options()),
             stage
           ),
         true <- json_content_type?(headers),
         {:ok, data} <- decode_response(body, stage) do
      {:ok, data}
    else
      false -> metadata_failure(stage, :invalid_content_type)
      {:error, _reason} -> {:error, :invalid_oauth_metadata}
      _error -> metadata_failure(stage, :invalid_metadata)
    end
  end

  defp metadata_url(url, stage) do
    if URL.public_https_url?(url), do: :ok, else: metadata_failure(stage, :unsafe_endpoint)
  end

  defp metadata_failure(stage, reason) do
    Diagnostics.record(stage, reason)
    {:error, :invalid_oauth_metadata}
  end

  defp authorization_lifetime(nil), do: {:ok, @request_lifetime_seconds}

  defp authorization_lifetime(seconds) when is_integer(seconds) and seconds > 0,
    do: {:ok, min(seconds, @request_lifetime_seconds)}

  defp authorization_lifetime(_seconds), do: authorization_failure()

  defp authorization_failure do
    Diagnostics.record(:authorization, :invalid_metadata)
    {:error, :oauth_authorization_rejected}
  end

  defp consume_request(state, issuer) do
    with %OAuthRequest{} = request <- Repo.get(OAuthRequest, state),
         :ok <- validate_callback(request, issuer) do
      Repo.transaction(fn ->
        case active_owner(request.user_id, true) do
          :ok -> :ok
          {:error, reason} -> Repo.rollback(reason)
        end

        # Rotate the public callback state into an unguessable server-only
        # completion ticket. A replay of the original state sees no row, but
        # sign-out can still revoke an exchange already in flight by user_id.
        # The bounded request lifetime also expires abandoned private tickets.
        completion_state = random_token(32)
        now = DateTime.utc_now()

        query =
          OAuthRequest
          |> where([request], request.state == ^state and request.issuer == ^issuer)
          |> where([request], request.expires_at > ^now)
          |> select([request], request)

        case Repo.update_all(query, set: [state: completion_state]) do
          {1, [claimed]} -> claimed
          {0, _rows} -> Repo.rollback(:oauth_request_not_found)
        end
      end)
    else
      nil -> {:error, :oauth_request_not_found}
      {:error, _reason} = error -> error
    end
  end

  defp active_owner(nil, _lock_user), do: {:error, :user_not_found}

  defp active_owner(user_id, lock_user) do
    query = from(user in User, where: user.id == ^user_id)
    query = if lock_user, do: lock(query, "FOR UPDATE"), else: query

    case Repo.one(query) do
      %User{local: true, is_active: true} -> :ok
      %User{local: false} -> {:error, :not_local}
      %User{} -> {:error, :inactive_user}
      nil -> {:error, :user_not_found}
    end
  end

  defp validate_callback(request, issuer) do
    cond do
      DateTime.compare(request.expires_at, DateTime.utc_now()) != :gt ->
        Diagnostics.record(:callback, :request_expired)
        {:error, :oauth_identity_mismatch}

      not secure_equal?(request.issuer, issuer) ->
        Diagnostics.record(:callback, :issuer_mismatch)
        {:error, :oauth_identity_mismatch}

      true ->
        :ok
    end
  end

  defp validate_token(token, stage, requested_scope, expected_subject \\ nil) do
    case Token.validate(token, requested_scope, expected_subject) do
      :ok -> :ok
      {:error, reason} -> token_failure(stage, reason)
    end
  end

  defp token_failure(stage, reason) do
    Diagnostics.record(stage, reason)
    code = if stage == :token_refresh, do: :oauth_refresh_rejected, else: :oauth_identity_mismatch
    {:error, code}
  end

  defp http_response({:ok, response}, stage), do: http_response({:ok, response, nil}, stage)

  defp http_response({:ok, %{status: status} = response, nonce}, stage) do
    metadata? = stage in [:resource_metadata, :server_metadata]

    if status == 200 or (not metadata? and status in 200..299) do
      {:ok, response, nonce}
    else
      Diagnostics.record(stage, {:http_status, status})
      {:error, http_rejection(stage)}
    end
  end

  defp http_response(error, stage) do
    Diagnostics.record(stage, error)
    Diagnostics.safe_error(error)
  end

  defp http_rejection(:authorization), do: :oauth_authorization_rejected
  defp http_rejection(:token_exchange), do: :oauth_token_rejected
  defp http_rejection(:token_refresh), do: :oauth_refresh_rejected
  defp http_rejection(_stage), do: :invalid_oauth_metadata

  defp decode_response(body, stage) do
    case decode_json(body) do
      {:ok, _data} = result ->
        result

      {:error, reason} = error ->
        kind =
          if reason == :oauth_response_too_large, do: :oversized_response, else: :invalid_json

        Diagnostics.record(stage, kind)
        error
    end
  end

  defp safe_endpoint(url) when is_binary(url) do
    case URI.parse(url) do
      %URI{scheme: "https", host: host, userinfo: nil, fragment: nil}
      when is_binary(host) ->
        if URL.public_https_url?(url), do: {:ok, url}, else: {:error, :unsafe_oauth_endpoint}

      _uri ->
        {:error, :unsafe_oauth_endpoint}
    end
  end

  defp safe_endpoint(_url), do: {:error, :unsafe_oauth_endpoint}

  defp decode_json(body) when is_binary(body) and byte_size(body) <= @maximum_metadata_bytes do
    case Jason.decode(body) do
      {:ok, %{} = data} -> {:ok, data}
      _error -> {:error, :invalid_oauth_response}
    end
  end

  defp decode_json(_body), do: {:error, :oauth_response_too_large}

  defp json_content_type?(headers) do
    Enum.any?(List.wrap(headers), fn
      {key, value} when is_binary(key) and is_binary(value) ->
        String.valid?(key) and String.valid?(value) and
          String.downcase(key) == "content-type" and
          value |> String.downcase() |> String.split(";", parts: 2) |> hd() |> String.trim() ==
            "application/json"

      _header ->
        false
    end)
  end

  defp secure_equal?(left, right)
       when is_binary(left) and is_binary(right) and byte_size(left) == byte_size(right),
       do: Plug.Crypto.secure_compare(left, right)

  defp secure_equal?(_left, _right), do: false

  defp client_id, do: external_origin() <> "/api/v1/atproto/oauth/client-metadata.json"
  defp redirect_uri, do: external_origin() <> "/api/v1/atproto/oauth/callback"

  defp external_origin do
    Pleroma.Web.Endpoint.url()
    |> URL.normalize_origin()
    |> case do
      {:ok, origin} -> origin
      _error -> "https://localhost"
    end
  end

  defp scope do
    Config.get([Pleroma.ATProto, :oauth_scope], @default_scope)
  end

  defp form_headers do
    [
      {"accept", "application/json"},
      {"content-type", "application/x-www-form-urlencoded"}
    ]
  end

  defp request_options do
    [
      pool: :federation,
      recv_timeout: Config.get([Pleroma.ATProto, :request_timeout_ms], 10_000)
    ]
  end

  defp random_token(bytes) do
    bytes |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)
  end

  defp normalize_error({:error, _reason} = error), do: error
  defp normalize_error(_error), do: {:error, :oauth_failed}
end

# end of atproto/oauth.ex
