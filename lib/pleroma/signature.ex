# Unfathomably BE - signature.ex
# Resolves actor-controlled keys and verifies incoming HTTP signatures.
# Owns key/identity binding, not inbox ingestion or object authorization.
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Signature do
  @behaviour HTTPSignatures.Adapter

  alias Pleroma.Config
  alias Pleroma.EctoType.ActivityPub.ObjectValidators
  alias Pleroma.HTTP.MessageSignatures
  alias Pleroma.HTTP.SharedKeyDocument
  alias Pleroma.Keys
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub

  import Plug.Conn, only: [assign: 3, get_req_header: 2, put_req_header: 3]

  @cachex Config.get([:cachex, :provider], Cachex)
  @http_signatures_impl Application.compile_env(
                          :pleroma,
                          [__MODULE__, :http_signatures_impl],
                          HTTPSignatures
                        )

  @known_suffixes ["/publickey", "/main-key"]
  @legacy_signature_max_age_seconds 43_200
  @legacy_signature_clock_skew_seconds 300
  @legacy_signature_future_retry_limit_seconds 1_200
  @legacy_payload_methods ["POST", "PUT", "PATCH"]
  @public_key_refetch_cooldown_seconds 300
  @shared_public_key_cache :shared_signature_key_cache
  @shared_public_key_cache_ttl :timer.seconds(30)
  # Match the actor-method admission budget and keep history/bundled PEM from
  # multiplying per-request cryptographic work beyond the selected signature.
  @maximum_signature_public_keys 16

  def key_id_to_actor_id("acct:" <> address = key_id) do
    # Some older peers identify their signing key with an acct URI. Keep that
    # WebFinger path, but do not let a malformed key ID choose the lookup host.
    with true <-
           String.match?(
             address,
             ~r/\A[^@\s\/?#\x00-\x1F\x7F]+@[^@\s\/?#\x00-\x1F\x7F]+\z/u
           ),
         {:ok, %{"ap_id" => ap_id}} <- Pleroma.Web.WebFinger.finger(key_id),
         {:ok, actor_id} <- ObjectValidators.ObjectID.cast(ap_id) do
      {:ok, actor_id}
    else
      _ -> {:error, :invalid_key_id}
    end
  rescue
    URI.Error -> {:error, :invalid_key_id}
    ArgumentError -> {:error, :invalid_key_id}
  end

  def key_id_to_actor_id(key_id) when is_binary(key_id) do
    # A keyId comes from an untrusted Signature header. Reject non-web IDs
    # before actor discovery rather than sending malformed values to WebFinger.
    with %URI{scheme: scheme, host: host, userinfo: nil} = uri <- URI.parse(key_id),
         true <- scheme in ["http", "https"] and is_binary(host) and host != "" do
      maybe_ap_id =
        uri
        |> Map.put(:fragment, nil)
        |> remove_suffix(@known_suffixes)
        |> URI.to_string()

      case ObjectValidators.ObjectID.cast(maybe_ap_id) do
        {:ok, ap_id} ->
          {:ok, ap_id}

        _ ->
          case Pleroma.Web.WebFinger.finger(maybe_ap_id) do
            {:ok, %{"ap_id" => ap_id}} -> {:ok, ap_id}
            _ -> {:error, maybe_ap_id}
          end
      end
    else
      _ -> {:error, :invalid_key_id}
    end
  rescue
    URI.Error -> {:error, :invalid_key_id}
    ArgumentError -> {:error, :invalid_key_id}
  end

  def key_id_to_actor_id(_key_id), do: {:error, :invalid_key_id}

  defp remove_suffix(uri, [test | rest]) do
    if not is_nil(uri.path) and String.ends_with?(uri.path, test) do
      # These compatibility names describe the final key endpoint only. Earlier
      # path components can legitimately contain the same name and are part of
      # the actor's identity, so remove exactly one trailing occurrence.
      actor_path = binary_part(uri.path, 0, byte_size(uri.path) - byte_size(test))
      Map.put(uri, :path, actor_path)
    else
      remove_suffix(uri, rest)
    end
  end

  defp remove_suffix(uri, []), do: uri

  def fetch_public_key(conn) do
    case fetch_shared_public_key(conn) do
      {:ok, public_key} -> {:ok, public_key}
      _error -> fetch_actor_public_key(conn)
    end
  end

  def refetch_public_key(conn) do
    cond do
      MessageSignatures.present?(conn) ->
        refetch_request_key(conn, &validate_conn_with_key/2)

      legacy_request_bound?(conn, signature_for_conn(conn)) ->
        # Queued retries preserve the wire request. Rebuild the signing
        # inputs from its method and path before checking the refreshed keys.
        requests = Enum.map(legacy_request_targets(conn), &put_legacy_request_target(conn, &1))

        refetch_request_key(conn, fn _conn, public_key ->
          Enum.any?(requests, &validate_conn_with_key(&1, public_key))
        end)

      true ->
        {:error, :error}
    end
  end

  defp refetch_request_key(conn, validate_key) do
    case fetch_shared_public_key(conn) do
      {:ok, public_key} -> {:ok, public_key}
      _error -> refetch_actor_public_key(conn, validate_key)
    end
  end

  defp fetch_actor_public_key(conn) do
    with kid when is_binary(kid) <- key_id_for_conn(conn),
         {:ok, actor_id} <- actor_id_for_conn(conn, kid),
         {:ok, public_keys} <- signing_public_keys_for_ap_id(actor_id, kid) do
      public_keys
      |> Enum.take(@maximum_signature_public_keys)
      |> Enum.find(&validate_conn_with_key(conn, &1))
      |> case do
        nil -> {:error, :error}
        public_key -> {:ok, public_key}
      end
    else
      _error -> {:error, :error}
    end
  end

  defp refetch_actor_public_key(conn, validate_key) do
    with kid when is_binary(kid) <- key_id_for_conn(conn),
         {:ok, actor_id} <- actor_id_for_conn(conn, kid),
         {:ok, _refreshed_key} <- refetch_public_key_for_actor(actor_id),
         {:ok, public_keys} <- signing_public_keys_for_ap_id(actor_id, kid) do
      public_keys
      |> Enum.take(@maximum_signature_public_keys)
      |> Enum.find(&validate_key.(conn, &1))
      |> case do
        nil -> {:error, :error}
        public_key -> {:ok, public_key}
      end
    else
      _error -> {:error, :error}
    end
  end

  def get_actor_id(conn) do
    with kid when is_binary(kid) <- key_id_for_conn(conn),
         {:ok, actor_id} <- actor_id_for_conn(conn, kid) do
      {:ok, actor_id}
    else
      e ->
        {:error, e}
    end
  end

  def sign(%User{keys: keys} = user, headers) do
    with {:ok, private_key, _} <- Keys.keys_from_pem(keys) do
      HTTPSignatures.sign(private_key, user.ap_id <> "#main-key", normalize_headers(headers))
    else
      _ -> {:error, :invalid_signing_key}
    end
  end

  def sign_rfc9421(%User{keys: keys} = user, method, target_uri, headers) do
    with {:ok, private_key, _} <- Keys.keys_from_pem(keys) do
      MessageSignatures.sign(
        private_key,
        user.ap_id <> "#main-key",
        method,
        target_uri,
        headers
      )
    end
  end

  defp normalize_headers(headers) do
    Map.new(headers, fn {key, value} -> {normalize_header_key(key), value} end)
  end

  defp normalize_header_key(key) when is_atom(key) do
    key
    |> Atom.to_string()
    |> String.downcase()
  end

  defp normalize_header_key(key) when is_binary(key), do: String.downcase(key)

  def signed_date, do: signed_date(NaiveDateTime.utc_now())

  def signed_date(%NaiveDateTime{} = date) do
    Timex.format!(date, "{WDshort}, {0D} {Mshort} {YYYY} {h24}:{m}:{s} GMT")
  end

  @spec validate_signature(map(), String.t()) :: boolean()
  def validate_signature(conn, request_target) do
    # Newer drafts for HTTP signatures now use @request-target instead of the
    # old (request-target). We'll now support both for incoming signatures.
    conn
    |> put_legacy_request_target(request_target)
    |> validate_conn_or_historical_keys()
  end

  defp put_legacy_request_target(conn, request_target) do
    conn
    |> put_req_header("(request-target)", request_target)
    |> put_req_header("@request-target", request_target)
  end

  @type validation_error :: :invalid_signature | :key_unavailable | atom()
  @type validation_result :: :ok | {:error, validation_error()}

  @spec validate_signature(map()) :: boolean()
  def validate_signature(conn) do
    validate_signature_result(conn) == :ok
  end

  @spec validate_signature_result(map()) :: validation_result()
  def validate_signature_result(conn) do
    case validate_signature_identity(conn) do
      {:ok, _actor_id} -> :ok
      {:error, _reason} = error -> error
    end
  end

  @doc "Verifies the signature and returns the actor whose key verified it."
  def validate_signature_identity(conn) do
    case validate_signature_identity_with_request(conn) do
      {:ok, actor_id, _verified_request} -> {:ok, actor_id}
      error -> error
    end
  end

  @doc """
  Returns the verified actor and the request carrying only its selected signature.

  Inbox consumers must keep this request when inspecting signed header coverage.
  An invalid dictionary member must not lend its key or components to another
  member which actually authenticated the request.
  """
  def validate_signature_identity_with_request(conn) do
    # Only this verification invocation may establish key-owner evidence.
    # A caller's general actor_id assign, or earlier candidate, is not proof.
    conn = %{conn | assigns: Map.delete(conn.assigns, :signature_verification_actor)}

    if MessageSignatures.present?(conn) do
      validate_message_signature_identity(conn)
    else
      case validate_legacy_signature_identity(conn) do
        {:ok, actor_id} -> {:ok, actor_id, conn}
        error -> error
      end
    end
  end

  # A peer with a fast clock must not bypass the normal five-minute admission
  # window. A bounded, already-verifiable request can instead wait in Oban
  # until its signed time enters that window.
  def future_valid_signature_delay(conn) do
    signature = signature_for_conn(conn)
    now = System.system_time(:second)

    with false <- MessageSignatures.present?(conn),
         true <- legacy_request_bound?(conn, signature),
         {:ok, timestamp} <- legacy_signed_timestamp(conn, signature),
         true <- timestamp > now + @legacy_signature_clock_skew_seconds,
         true <- timestamp <= now + @legacy_signature_future_retry_limit_seconds,
         :ok <- validate_legacy_payload_binding(conn, signature),
         true <- validate_legacy_cryptographic_signature(conn) do
      {:ok, timestamp - now - @legacy_signature_clock_skew_seconds + 2}
    else
      _ -> :error
    end
  rescue
    _ -> :error
  catch
    _, _ -> :error
  end

  defp validate_legacy_signature_identity(conn) do
    signature = signature_for_conn(conn)

    with true <- legacy_request_bound?(conn, signature),
         :ok <- validate_legacy_freshness(conn, signature),
         :ok <- validate_legacy_payload_binding(conn, signature),
         key_id when is_binary(key_id) <- key_id_for_conn(conn),
         {:ok, actor_id} <- actor_id_for_conn(conn, key_id),
         conn = assign(conn, :signature_verification_actor, {key_id, actor_id}),
         true <- validate_legacy_cryptographic_signature(conn) do
      {:ok, actor_id}
    else
      _ -> {:error, :invalid_signature}
    end
  end

  # The legacy verifier already requires both fields. Reject an unbound
  # request before resolving its actor or choosing among that actor's keys.
  defp legacy_request_bound?(conn, signature) do
    headers = signature["headers"] || []

    "host" in headers and Enum.any?(get_req_header(conn, "host"), &(&1 != "")) and
      ("(request-target)" in headers or "@request-target" in headers)
  end

  defp validate_legacy_cryptographic_signature(conn) do
    Enum.any?(legacy_request_targets(conn), &validate_signature(conn, &1))
  end

  defp legacy_request_targets(conn) do
    request_target = String.downcase("#{conn.method}") <> " #{conn.request_path}"

    # A signed query is checked first. Older peers sign only the path, so
    # retain that form for both live authentication and key refresh.
    case conn.query_string do
      "" -> [request_target]
      query -> [request_target <> "?" <> query, request_target]
    end
  end

  defp validate_legacy_freshness(conn, signature) do
    conn
    |> legacy_signed_timestamp(signature)
    |> validate_legacy_timestamp()
  end

  defp legacy_signed_timestamp(conn, signature) do
    headers = legacy_signature_headers(signature)

    cond do
      "(created)" in headers ->
        signature
        |> Map.get("created")
        |> parse_legacy_created()

      "date" in headers ->
        case get_req_header(conn, "date") do
          [date] -> parse_legacy_http_date(date)
          _ -> {:error, :invalid_date}
        end

      true ->
        {:error, :missing_signature_time}
    end
  end

  defp validate_legacy_payload_binding(%{method: method} = conn, signature)
       when method in @legacy_payload_methods do
    headers = legacy_signature_headers(signature)

    cond do
      "digest" in headers and get_req_header(conn, "digest") != [] ->
        :ok

      "content-digest" in headers and
          get_in(conn, [Access.key(:assigns, %{}), :content_digest_valid]) == true ->
        :ok

      true ->
        {:error, :missing_verified_digest}
    end
  end

  defp validate_legacy_payload_binding(_conn, _signature), do: :ok

  defp legacy_signature_headers(%{"headers" => headers}) when is_list(headers) do
    Enum.map(headers, &String.downcase/1)
  end

  defp legacy_signature_headers(_signature), do: []

  defp parse_legacy_created(value) when is_integer(value), do: {:ok, value}

  defp parse_legacy_created(value) when is_binary(value) do
    case Integer.parse(value) do
      {timestamp, ""} -> {:ok, timestamp}
      _ -> {:error, :invalid_created}
    end
  end

  defp parse_legacy_created(_value), do: {:error, :invalid_created}

  defp parse_legacy_http_date(value) when is_binary(value) do
    case :httpd_util.convert_request_date(String.to_charlist(value)) do
      {{year, month, day}, {hour, minute, second}} ->
        with {:ok, naive} <-
               NaiveDateTime.new(year, month, day, hour, minute, second),
             {:ok, datetime} <- DateTime.from_naive(naive, "Etc/UTC") do
          {:ok, DateTime.to_unix(datetime)}
        else
          _ -> {:error, :invalid_date}
        end

      _ ->
        {:error, :invalid_date}
    end
  rescue
    _ -> {:error, :invalid_date}
  catch
    _, _ -> {:error, :invalid_date}
  end

  defp parse_legacy_http_date(_value), do: {:error, :invalid_date}

  defp validate_legacy_timestamp({:ok, timestamp}) do
    now = System.system_time(:second)

    cond do
      timestamp > now + @legacy_signature_clock_skew_seconds ->
        {:error, :signature_from_future}

      timestamp < now - @legacy_signature_max_age_seconds ->
        {:error, :stale_signature}

      true ->
        :ok
    end
  end

  defp validate_legacy_timestamp(error), do: error

  defp validate_message_signature_identity(conn) do
    with {:ok, candidates} <- MessageSignatures.verification_candidates(conn) do
      Enum.reduce_while(candidates, {:error, :invalid_signature}, fn candidate, previous ->
        case validate_single_message_signature_identity(candidate) do
          {:ok, actor_id} ->
            {:halt, {:ok, actor_id, candidate}}

          {:error, :key_unavailable} = error ->
            {:cont, error}

          {:error, _reason} = error ->
            {:cont, if(previous == {:error, :key_unavailable}, do: previous, else: error)}
        end
      end)
    end
  end

  defp validate_single_message_signature_identity(conn) do
    with :ok <- MessageSignatures.validate_request_metadata(conn),
         {:ok, kid} <- MessageSignatures.key_id(conn),
         {:ok, actor_id} <- actor_id_for_conn(conn, kid),
         :ok <- validate_message_signature_for_actor_result(conn, actor_id) do
      {:ok, actor_id}
    else
      {:error, reason} -> {:error, reason}
    end
  end

  defp validate_message_signature_for_actor_result(conn, actor_id) do
    current_result = validate_current_message_signature(conn, actor_id)

    case current_result do
      :ok ->
        :ok

      _ ->
        # A still-valid historical key needs no forced fetch merely because
        # the actor's current key belongs to a different algorithm family.
        historical_result =
          if current_result == {:error, :algorithm_key_mismatch},
            do: validate_message_signature_with_historical_keys(conn, actor_id),
            else: {:error, :not_attempted}

        if historical_result == :ok do
          :ok
        else
          refreshed_result = validate_refreshed_message_signature(conn, actor_id, current_result)

          case refreshed_result do
            :ok ->
              :ok

            _ ->
              case validate_message_signature_with_historical_keys(conn, actor_id) do
                :ok -> :ok
                _ -> final_message_signature_error([current_result, refreshed_result])
              end
          end
        end
    end
  end

  defp validate_current_message_signature(conn, actor_id) do
    actor_id
    |> signing_public_keys_for_ap_id(key_id_for_conn(conn))
    |> validate_fetched_message_keys(conn)
  end

  defp validate_refreshed_message_signature(conn, actor_id, current_result) do
    fetch_result =
      if current_result == {:error, :algorithm_key_mismatch} do
        if claim_algorithm_family_refresh(actor_id),
          do: refresh_public_key_for_actor(actor_id),
          else: User.get_or_fetch_public_key_for_ap_id(actor_id)
      else
        refetch_public_key_for_actor(actor_id)
      end

    with {:ok, _public_key} <- fetch_result do
      actor_id
      |> signing_public_keys_for_ap_id(key_id_for_conn(conn))
      |> validate_fetched_message_keys(conn)
    else
      error -> classify_key_fetch_error(error)
    end
  end

  # A failed signature can be supplied by an unauthenticated peer, so it must
  # not provide an unlimited synchronous actor-refresh primitive. Fresh actors
  # reuse their cached key; missing or stale actors retain the normal rotation
  # recovery path.
  defp refetch_public_key_for_actor(actor_id) do
    if public_key_refetch_due?(actor_id) do
      refresh_public_key_for_actor(actor_id)
    else
      User.get_or_fetch_public_key_for_ap_id(actor_id)
    end
  end

  defp refresh_public_key_for_actor(actor_id) do
    with {:ok, _user} <- ActivityPub.make_user_from_ap_id(actor_id) do
      User.get_or_fetch_public_key_for_ap_id(actor_id)
    end
  end

  # A declared family mismatch can be a genuine rotation, but is not proof of
  # one. Claim a bounded exception to the normal freshness cooldown. Cachex's
  # Courier can return the same miss result to several waiters, so the unique
  # claimant reference, not the :commit tag, determines who may perform I/O.
  # This budget is per application node, not a distributed authorization claim.
  defp claim_algorithm_family_refresh(actor_id) do
    claim_public_key_refresh({__MODULE__, :algorithm_family_refresh, actor_id})
  end

  # Shared-key failures are also unauthenticated input. Keep their refresh
  # allowance distinct from actor-family rotation, but use the same configured
  # cooldown and unique Courier claimant rather than granting every waiter I/O.
  defp claim_shared_public_key_refresh(conn) do
    with kid when is_binary(kid) <- key_id_for_conn(conn),
         {:ok, actor_id} <- shared_key_actor_id(conn, kid) do
      claim_public_key_refresh({__MODULE__, :shared_key_refresh, actor_id, kid})
    else
      _ -> false
    end
  end

  defp claim_public_key_refresh(cache_key) do
    claimant = make_ref()
    expiry = :timer.seconds(max(public_key_refetch_cooldown_seconds(), 1))

    case @cachex.fetch(@shared_public_key_cache, cache_key, fn ->
           {:commit, claimant, expire: expiry}
         end) do
      {status, ^claimant} when status in [:ok, :commit] -> true
      _ -> false
    end
  rescue
    _ -> false
  catch
    _, _ -> false
  end

  defp public_key_refetch_due?(actor_id) do
    case User.get_by_ap_id(actor_id) do
      %User{last_refreshed_at: %NaiveDateTime{} = refreshed_at, public_key: public_key}
      when is_binary(public_key) and public_key != "" ->
        NaiveDateTime.diff(NaiveDateTime.utc_now(), refreshed_at, :second) >=
          public_key_refetch_cooldown_seconds()

      _ ->
        true
    end
  end

  defp public_key_refetch_cooldown_seconds do
    case Config.get(
           [:activitypub, :public_key_refetch_cooldown_seconds],
           @public_key_refetch_cooldown_seconds
         ) do
      seconds when is_integer(seconds) and seconds >= 0 -> seconds
      _ -> @public_key_refetch_cooldown_seconds
    end
  end

  defp validate_fetched_message_keys({:ok, public_keys}, conn) when is_list(public_keys) do
    results =
      public_keys
      |> Enum.take(@maximum_signature_public_keys)
      |> Enum.map(&MessageSignatures.validate_result(conn, &1))

    cond do
      :ok in results ->
        :ok

      results != [] and Enum.all?(results, &(&1 == {:error, :algorithm_key_mismatch})) ->
        {:error, :algorithm_key_mismatch}

      true ->
        {:error, :invalid_signature}
    end
  end

  defp validate_fetched_message_keys({:error, :invalid_signature}, _conn),
    do: {:error, :invalid_signature}

  defp validate_fetched_message_keys(error, _conn), do: classify_key_fetch_error(error)

  defp validate_message_signature_with_historical_keys(conn, actor_id) do
    with {:ok, public_keys} <- historical_public_keys_for_ap_id(actor_id, key_id_for_conn(conn)) do
      if public_keys
         |> Enum.take(@maximum_signature_public_keys)
         |> Enum.any?(&(MessageSignatures.validate_result(conn, &1) == :ok)) do
        :ok
      else
        {:error, :invalid_signature}
      end
    else
      _ -> {:error, :invalid_signature}
    end
  end

  defp final_message_signature_error(results) do
    if {:error, :key_unavailable} in results do
      {:error, :key_unavailable}
    else
      {:error, :invalid_signature}
    end
  end

  defp classify_key_fetch_error({:error, reason})
       when reason in [:not_found, :forbidden, :unauthorized, :invalid_uri],
       do: {:error, :invalid_signature}

  defp classify_key_fetch_error({:error, {:http, status}})
       when status in [400, 401, 403, 404, 405, 406, 410, 422],
       do: {:error, :invalid_signature}

  defp classify_key_fetch_error(_), do: {:error, :key_unavailable}

  defp validate_conn_or_historical_keys(conn) do
    case signature_for_conn(conn) do
      signature when map_size(signature) > 0 ->
        case apply(@http_signatures_impl, :validate_conn, [conn]) do
          true ->
            true

          _ ->
            validate_with_shared_public_key(conn) ||
              validate_with_actor_or_historical_keys(conn)
        end

      _ ->
        false
    end
  rescue
    _ ->
      validate_with_shared_public_key(conn) ||
        validate_with_actor_or_historical_keys(conn)
  catch
    _, _ ->
      validate_with_shared_public_key(conn) ||
        validate_with_actor_or_historical_keys(conn)
  end

  defp validate_with_actor_or_historical_keys(conn) do
    validate_with_current_actor_keys(conn) || validate_with_historical_keys(conn)
  end

  defp validate_with_current_actor_keys(conn) do
    with %{"keyId" => kid} <- signature_for_conn(conn),
         {:ok, actor_id} <- actor_id_for_conn(conn, kid),
         {:ok, public_keys} <- signing_public_keys_for_ap_id(actor_id, kid) do
      public_keys
      |> Enum.take(@maximum_signature_public_keys)
      |> Enum.any?(&validate_conn_with_key(conn, &1))
    else
      _ -> false
    end
  end

  defp validate_with_historical_keys(conn) do
    with %{"keyId" => kid} <- signature_for_conn(conn),
         {:ok, actor_id} <- actor_id_for_conn(conn, kid),
         {:ok, public_keys} <- historical_public_keys_for_ap_id(actor_id, key_id_for_conn(conn)) do
      public_keys
      |> Enum.take(@maximum_signature_public_keys)
      |> Enum.any?(&validate_conn_with_key(conn, &1))
    else
      _ -> false
    end
  end

  defp signing_public_keys_for_ap_id(actor_id, key_id) do
    with {:ok, %User{} = user} <- User.get_or_fetch_by_ap_id(actor_id),
         true <- same_actor_uri?(user.ap_id, actor_id) do
      case Keys.signature_public_keys(user, key_id) do
        {:error, :invalid_signature} = error ->
          normalized_key_id = normalize_signature_key_id(key_id, actor_id, user.ap_id)

          if normalized_key_id == key_id do
            recover_original_key_metadata(user, key_id, error)
          else
            case Keys.signature_public_keys(user, normalized_key_id) do
              {:error, :invalid_signature} ->
                recover_original_key_metadata(user, key_id, error)

              result ->
                result
            end
          end

        result ->
          result
      end
    else
      _ -> {:error, :key_unavailable}
    end
  end

  # HTTP treats an omitted default port and its explicit value as the same
  # authority. Some peers use that equivalent spelling in their key ID while
  # their fetched actor document uses the canonical no-port form. Keep every
  # other identity component exact before accepting the cached actor's key.
  defp same_actor_uri?(left, right) when is_binary(left) and is_binary(right) do
    with {:ok, _left} <- ObjectValidators.ObjectID.cast(left),
         {:ok, _right} <- ObjectValidators.ObjectID.cast(right),
         %URI{
           scheme: left_scheme,
           host: left_host,
           port: _left_port,
           path: left_path,
           query: left_query,
           fragment: left_fragment,
           userinfo: nil
         } = left_uri <- URI.parse(left),
         %URI{
           scheme: right_scheme,
           host: right_host,
           port: _right_port,
           path: right_path,
           query: right_query,
           fragment: right_fragment,
           userinfo: nil
         } = right_uri <- URI.parse(right),
         true <- String.downcase(left_scheme) == String.downcase(right_scheme),
         true <- String.downcase(left_host) == String.downcase(right_host),
         true <- left_path == right_path,
         true <- left_query == right_query,
         true <- left_fragment == right_fragment,
         true <- actor_uri_port(left_uri) == actor_uri_port(right_uri) do
      true
    else
      _ -> false
    end
  rescue
    URI.Error -> false
  end

  defp same_actor_uri?(_left, _right), do: false

  defp actor_uri_port(%URI{port: nil, scheme: scheme}),
    do: URI.default_port(String.downcase(scheme))

  defp actor_uri_port(%URI{port: port}), do: port

  defp normalize_signature_key_id(key_id, actor_id, stored_actor_id)
       when is_binary(key_id) do
    with true <- same_actor_uri?(actor_id, stored_actor_id),
         %URI{userinfo: nil} = key_uri <- URI.parse(key_id),
         key_actor_uri <- key_uri |> Map.put(:fragment, nil) |> remove_suffix(@known_suffixes),
         {:ok, key_actor_id} <- ObjectValidators.ObjectID.cast(URI.to_string(key_actor_uri)),
         true <- same_actor_uri?(key_actor_id, stored_actor_id),
         %URI{userinfo: nil} = stored_actor_uri <- URI.parse(stored_actor_id) do
      key_uri
      |> Map.put(:scheme, stored_actor_uri.scheme)
      |> Map.put(:host, stored_actor_uri.host)
      |> Map.put(:port, stored_actor_uri.port)
      |> URI.to_string()
    else
      _ -> key_id
    end
  rescue
    URI.Error -> key_id
  end

  defp normalize_signature_key_id(key_id, _actor_id, _stored_actor_id), do: key_id

  # Older caches retained verificationMethod but discarded publicKey names.
  # A genuine RSA peer in that state needs one bounded metadata refresh, not
  # permission to borrow another declared key. Reuse the existing single-flight
  # five-minute actor-refresh claim, including when the recovery fetch fails.
  defp recover_original_key_metadata(user, key_id, error) do
    with true <- original_key_metadata_missing?(user),
         true <- claim_algorithm_family_refresh(user.ap_id),
         {:ok, %User{} = refreshed} <- ActivityPub.make_user_from_ap_id(user.ap_id) do
      Keys.signature_public_keys(refreshed, key_id)
    else
      _ -> error
    end
  end

  defp original_key_metadata_missing?(%User{actor_extensions: extensions})
       when is_map(extensions) do
    not Map.has_key?(extensions, "publicKey") and
      Enum.any?(["verificationMethod", "assertionMethod"], fn field ->
        extensions[field] not in [nil, [], %{}]
      end)
  end

  defp original_key_metadata_missing?(_user), do: false

  defp historical_public_keys_for_ap_id(actor_id, key_id) do
    user = User.get_cached_by_ap_id(actor_id) || User.get_by_ap_id(actor_id)

    case user do
      %User{} ->
        case Keys.historical_signature_public_keys(user, key_id) do
          [_ | _] = public_keys -> {:ok, public_keys}
          [] -> :error
        end

      _ ->
        :error
    end
  end

  defp validate_conn_with_key(conn, {:ed25519, public_key})
       when is_binary(public_key) and byte_size(public_key) == 32 do
    headers = Map.new(conn.req_headers)
    signature = signature_for_conn(conn)
    signed_headers = signature["headers"] || []
    algorithm = signature["algorithm"] |> to_string() |> String.downcase()

    headers =
      headers
      |> Map.put("(created)", signature["created"])
      |> Map.put("(expires)", signature["expires"])

    # The legacy Cavage draft made the algorithm parameter optional.  The
    # parsed key already fixes this branch to Ed25519, so an omitted label
    # cannot select a weaker verifier.  Vervis signs shared-key deliveries in
    # this form.
    with true <- algorithm in ["", "hs2019", "ed25519"],
         true <- "host" in signed_headers,
         true <- "(request-target)" in signed_headers or "@request-target" in signed_headers,
         true <- signed_legacy_headers_present?(headers, signed_headers),
         encoded_signature when is_binary(encoded_signature) <- signature["signature"],
         {:ok, decoded_signature} when byte_size(decoded_signature) == 64 <-
           Base.decode64(encoded_signature),
         signing_string <- HTTPSignatures.build_signing_string(headers, signed_headers) do
      :crypto.verify(:eddsa, :none, signing_string, decoded_signature, [public_key, :ed25519])
    else
      _ -> false
    end
  rescue
    _ -> false
  catch
    _, _ -> false
  end

  defp validate_conn_with_key(conn, public_key) do
    HTTPSignatures.validate_conn(conn, public_key) == true
  rescue
    _ -> false
  catch
    _, _ -> false
  end

  defp signed_legacy_headers_present?(headers, signed_headers) do
    Enum.all?(signed_headers, fn header ->
      case headers[header] do
        value when is_binary(value) -> value != ""
        value when is_integer(value) -> true
        value when is_float(value) -> true
        _ -> false
      end
    end)
  end

  # Vervis and other ForgeFed implementations can use one Ed25519 key for
  # several same-origin resource actors. The key URL is not itself an actor,
  # so it must not pass through normal remote-user discovery. The signed actor
  # header supplies the identity only after this key validates the request.
  # The tuple binds the exact key ID to one resolved owner inside verification.
  # Refresh and fallback key paths must not rediscover a different acct owner.
  defp actor_id_for_conn(
         %{assigns: %{signature_verification_actor: {kid, actor_id}}},
         kid
       )
       when is_binary(kid) and is_binary(actor_id),
       do: {:ok, actor_id}

  defp actor_id_for_conn(conn, kid) do
    case shared_key_actor_id(conn, kid) do
      {:ok, actor_id} ->
        {:ok, actor_id}

      _error ->
        with {:ok, actor_id} <- key_id_to_actor_id(kid) do
          {:ok, payload_actor_id_for_declared_key(conn, actor_id, kid)}
        end
    end
  end

  # BookWyrm can publish a publicKey ID with one extra slash before its key
  # fragment while keeping owner and activity actor on the slash-free URL.
  # Only use that payload identity when it is the exact same-origin path alias
  # and the actor document itself declares this exact key ID and owner.
  defp payload_actor_id_for_declared_key(conn, key_actor_id, key_id) do
    with actor_id when is_binary(actor_id) <- signature_payload_actor_id(conn),
         true <- actor_id != key_actor_id,
         true <- one_trailing_slash_actor_alias?(key_actor_id, actor_id),
         {:ok, [_public_key | _]} <- signing_public_keys_for_ap_id(actor_id, key_id) do
      actor_id
    else
      _ -> key_actor_id
    end
  end

  defp signature_payload_actor_id(%{params: params}) when is_map(params) do
    case Map.get(params, "actor") do
      actor when is_binary(actor) -> actor
      actor when is_map(actor) -> Pleroma.Web.ActivityPub.Utils.get_ap_id(actor)
      _ -> nil
    end
  end

  defp signature_payload_actor_id(_conn), do: nil

  defp one_trailing_slash_actor_alias?(key_actor_id, actor_id) do
    with %URI{
           scheme: key_scheme,
           host: key_host,
           port: key_port,
           path: key_path,
           userinfo: nil,
           query: nil,
           fragment: nil
         } <- URI.parse(key_actor_id),
         %URI{
           scheme: actor_scheme,
           host: actor_host,
           port: actor_port,
           path: actor_path,
           userinfo: nil,
           query: nil,
           fragment: nil
         } <- URI.parse(actor_id),
         true <- is_binary(key_scheme) and is_binary(actor_scheme),
         true <- is_binary(key_host) and is_binary(actor_host),
         true <- String.downcase(key_scheme) in ["http", "https"],
         true <- String.downcase(key_scheme) == String.downcase(actor_scheme),
         true <- String.downcase(key_host) == String.downcase(actor_host),
         true <- key_port == actor_port,
         true <- trailing_slash_paths_alias?(key_path, actor_path) do
      true
    else
      _ -> false
    end
  rescue
    URI.Error -> false
  end

  defp trailing_slash_paths_alias?(key_path, actor_path)
       when is_binary(key_path) and is_binary(actor_path) do
    remove_single_trailing_slash(key_path) == actor_path or
      remove_single_trailing_slash(actor_path) == key_path
  end

  defp trailing_slash_paths_alias?(_key_path, _actor_path), do: false

  defp remove_single_trailing_slash(path) when byte_size(path) > 1 do
    if String.ends_with?(path, "/") do
      path_without_slash = binary_part(path, 0, byte_size(path) - 1)

      if path_without_slash != "" and not String.ends_with?(path_without_slash, "/"),
        do: path_without_slash
    end
  end

  defp remove_single_trailing_slash(_path), do: nil

  defp shared_key_actor_id(conn, kid) do
    with false <- MessageSignatures.present?(conn),
         %{"headers" => signed_headers} when is_list(signed_headers) <- signature_for_conn(conn),
         true <- "activitypub-actor" in Enum.map(signed_headers, &String.downcase/1),
         [actor_id] when is_binary(actor_id) <- get_req_header(conn, "activitypub-actor"),
         {:ok, actor_id} <- ObjectValidators.ObjectID.cast(actor_id),
         true <- separate_shared_key_candidate?(kid, actor_id) do
      {:ok, actor_id}
    else
      _error -> :error
    end
  end

  defp separate_shared_key_candidate?(kid, actor_id) do
    with %URI{scheme: "https", host: key_host, fragment: fragment, userinfo: nil} = key_uri <-
           URI.parse(kid),
         %URI{scheme: "https", host: actor_host, userinfo: nil} = actor_uri <-
           URI.parse(actor_id),
         true <- is_binary(key_host) and is_binary(actor_host),
         true <- fragment in [nil, ""],
         true <- same_https_origin?(key_uri, actor_uri) do
      normalize_https_url(key_uri) != normalize_https_url(actor_uri)
    else
      _error ->
        false
    end
  rescue
    URI.Error -> false
  end

  defp fetch_shared_public_key(conn) do
    case read_shared_public_key(conn) do
      {:ok, public_key, _source} -> {:ok, public_key}
      error -> error
    end
  end

  defp read_shared_public_key(conn) do
    with kid when is_binary(kid) <- key_id_for_conn(conn),
         {:ok, actor_id} <- shared_key_actor_id(conn, kid) do
      cache_key = {actor_id, kid}

      case shared_key_cache_get(cache_key) do
        {:ok, public_key} when not is_nil(public_key) ->
          {:ok, public_key, :cached}

        _error ->
          fetch_and_cache_shared_public_key(kid, actor_id, cache_key)
      end
    else
      error -> {:error, error}
    end
  end

  defp validate_with_shared_public_key(conn) do
    case read_shared_public_key(conn) do
      {:ok, public_key, :cached} ->
        validate_conn_with_key(conn, public_key) ||
          validate_refreshed_shared_public_key(conn)

      {:ok, public_key, :fetched} ->
        validate_conn_with_key(conn, public_key)

      _error ->
        false
    end
  end

  defp validate_refreshed_shared_public_key(conn) do
    with true <- claim_shared_public_key_refresh(conn),
         :ok <- delete_shared_public_key(conn),
         {:ok, public_key, :fetched} <- read_shared_public_key(conn) do
      validate_conn_with_key(conn, public_key)
    else
      _ -> false
    end
  end

  # A missing key can have many request waiters. Courier owns one bounded
  # document lookup; every waiter still verifies its own signature afterwards.
  # Cache failure may bypass only caching, never delegation or cryptography.
  defp fetch_and_cache_shared_public_key(kid, actor_id, cache_key) do
    case @cachex.fetch(@shared_public_key_cache, cache_key, fn ->
           case fetch_shared_key_document(kid, actor_id) do
             {:ok, public_key} ->
               {:commit, public_key, expire: @shared_public_key_cache_ttl}

             error ->
               {:ignore, error}
           end
         end) do
      {status, public_key} when status in [:ok, :commit] and not is_nil(public_key) ->
        {:ok, public_key, :fetched}

      {:ignore, error} ->
        error

      {:error, _reason} ->
        fetch_uncached_shared_public_key(kid, actor_id, cache_key)

      _ ->
        {:error, :invalid_shared_key_document}
    end
  rescue
    _ -> fetch_uncached_shared_public_key(kid, actor_id, cache_key)
  catch
    _, _ -> fetch_uncached_shared_public_key(kid, actor_id, cache_key)
  end

  defp fetch_uncached_shared_public_key(kid, actor_id, cache_key) do
    case fetch_shared_key_document(kid, actor_id) do
      {:ok, public_key} ->
        cache_shared_public_key(cache_key, public_key)
        {:ok, public_key, :fetched}

      error ->
        error
    end
  end

  defp cache_shared_public_key(cache_key, public_key) do
    _result =
      @cachex.put(
        @shared_public_key_cache,
        cache_key,
        public_key,
        expire: @shared_public_key_cache_ttl
      )

    :ok
  rescue
    _error -> :ok
  catch
    _kind, _error -> :ok
  end

  defp shared_key_cache_get(cache_key) do
    @cachex.get(@shared_public_key_cache, cache_key)
  rescue
    _error -> {:error, :cache_unavailable}
  catch
    _kind, _error -> {:error, :cache_unavailable}
  end

  defp delete_shared_public_key(conn) do
    with kid when is_binary(kid) <- key_id_for_conn(conn),
         {:ok, actor_id} <- shared_key_actor_id(conn, kid) do
      _result = @cachex.del(@shared_public_key_cache, {actor_id, kid})
    end

    :ok
  rescue
    _error -> :ok
  catch
    _kind, _error -> :ok
  end

  defp fetch_shared_key_document(kid, actor_id) do
    SharedKeyDocument.fetch(kid, actor_id)
  end

  defp same_https_origin?(left, right) when is_binary(left) and is_binary(right) do
    same_https_origin?(URI.parse(left), URI.parse(right))
  rescue
    URI.Error -> false
  end

  defp same_https_origin?(
         %URI{scheme: "https", host: left_host, port: left_port, userinfo: nil},
         %URI{scheme: "https", host: right_host, port: right_port, userinfo: nil}
       )
       when is_binary(left_host) and is_binary(right_host) do
    String.downcase(left_host) == String.downcase(right_host) and
      (left_port || 443) == (right_port || 443)
  end

  defp same_https_origin?(_left, _right), do: false

  defp normalize_https_url(%URI{} = uri) do
    uri
    |> Map.put(:host, String.downcase(uri.host))
    |> Map.put(:port, if(uri.port == 443, do: nil, else: uri.port))
    |> URI.to_string()
  end

  # Authentication parameters are unambiguous only when every name occurs once.
  # The dependency parser otherwise keeps the last value, which lets the key
  # lookup and verification path silently accept a malformed Signature header.
  defp signature_for_conn(conn) do
    with [signature] when is_binary(signature) <- get_req_header(conn, "signature"),
         true <- unique_signature_parameters?(signature) do
      HTTPSignatures.signature_for_conn(conn)
    else
      _ -> %{}
    end
  end

  defp key_id_for_conn(conn) do
    if MessageSignatures.present?(conn) do
      case MessageSignatures.key_id(conn) do
        {:ok, key_id} -> key_id
        _ -> nil
      end
    else
      case signature_for_conn(conn) do
        %{"keyId" => key_id} -> key_id
        _ -> nil
      end
    end
  end

  defp unique_signature_parameters?(signature) do
    parameter_names =
      signature
      |> String.split(",")
      |> Enum.map(fn parameter ->
        parameter
        |> String.split("=", parts: 2)
        |> hd()
        |> String.trim()
        |> String.downcase()
      end)

    parameter_names != [] and "" not in parameter_names and
      length(parameter_names) == MapSet.size(MapSet.new(parameter_names))
  end
end

# end of signature.ex
