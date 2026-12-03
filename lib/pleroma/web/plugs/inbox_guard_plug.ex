# Pleroma: A lightweight social networking server
# Copyright (c) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# InboxGuardPlug: Admit supported inbox envelopes without changing relationships.
# Consumes earlier verified signature identity; it does not verify keys itself.

defmodule Pleroma.Web.Plugs.InboxGuardPlug do
  import Plug.Conn
  import Pleroma.Constants, only: [activity_types: 0, allowed_activity_types_from_strangers: 0]

  alias Pleroma.Activity
  alias Pleroma.User

  require Logger

  def init(options), do: options

  def call(%{assigns: %{valid_signature: true}} = conn, _opts) do
    if Pleroma.Federation.enabled?() do
      conn =
        conn
        |> maybe_assign_implicit_actor()
        |> require_actor()
        |> require_activity_origin()

      if conn.halted, do: conn, else: filter_activity_types(conn, :acknowledge)
    else
      json(conn, 403, "Not federating")
    end
  end

  def call(conn, _opts) do
    if Pleroma.Federation.enabled?() do
      conn = conn |> require_actor() |> require_activity_origin()

      cond do
        conn.halted -> conn
        known_actor?(conn) -> filter_activity_types(conn, :acknowledge)
        unknown_actor_self_delete?(conn) -> acknowledge_unknown_actor_self_delete(conn)
        true -> filter_unknown_actor(conn)
      end
    else
      json(conn, 403, "Not federating")
    end
  end

  defp filter_activity_types(%{body_params: %{"type" => type}} = conn, mode)
       when is_binary(type) do
    if type in activity_types() do
      conn
    else
      handle_unsupported_activity(conn, mode)
    end
  end

  defp filter_activity_types(conn, _mode) do
    json(conn, 400, "Invalid activity type")
  end

  # FEP-7aa9 FeatureRequest intentionally permits an omitted actor. For direct
  # delivery, the verified HTTP Signature identifies the requester. Do not
  # apply this fallback to unsigned or relayed requests: those need a separately
  # authenticated origin proof before the relay may differ from the requester.
  defp maybe_assign_implicit_actor(
         %{
           assigns: %{user: %User{is_active: true} = signer},
           body_params: %{"type" => "FeatureRequest"} = body_params
         } = conn
       ) do
    if Map.get(body_params, "actor") in [nil, ""] and
         same_web_origin?(Map.get(body_params, "id"), signer.ap_id) do
      body_params = Map.put(body_params, "actor", signer.ap_id)

      params =
        if is_map(conn.params),
          do: Map.put(conn.params, "actor", signer.ap_id),
          else: body_params

      %{conn | body_params: body_params, params: params}
    else
      conn
    end
  end

  defp maybe_assign_implicit_actor(conn), do: conn

  defp same_web_origin?(left, right) do
    with {:ok, left_origin} <- web_origin(left),
         {:ok, right_origin} <- web_origin(right) do
      left_origin == right_origin
    else
      _invalid_origin -> false
    end
  end

  defp web_origin(uri) when is_binary(uri) do
    parsed = URI.parse(uri)
    scheme = parsed.scheme && String.downcase(parsed.scheme)
    host = parsed.host && String.downcase(parsed.host)

    if scheme in ["http", "https"] and is_binary(host) and host != "" and
         is_nil(parsed.userinfo) do
      # HTTP and HTTPS use their standard ports when no explicit port is given.
      default_port = if scheme == "https", do: 443, else: 80
      {:ok, {scheme, host, parsed.port || default_port}}
    else
      :error
    end
  rescue
    ArgumentError -> :error
  end

  defp web_origin(_uri), do: :error

  defp handle_unsupported_activity(conn, :acknowledge) do
    Logger.info(
      "Acknowledging unsupported activity at inbox guard " <>
        "actor=#{inspect(log_value(body_value(conn, "actor")))} " <>
        "activity_id=#{inspect(log_value(body_value(conn, "id")))} " <>
        "type=#{inspect(log_value(body_value(conn, "type")))} " <>
        "request_path=#{inspect(conn.request_path)}"
    )

    conn
    |> put_resp_content_type("text/plain")
    |> send_resp(202, "Unsupported activity acknowledged")
    |> halt()
  end

  defp handle_unsupported_activity(conn, :reject) do
    json(conn, 400, "Invalid activity type")
  end

  defp require_actor(%Plug.Conn{halted: true} = conn), do: conn

  defp require_actor(%{body_params: data} = conn) when is_map(data) do
    case Pleroma.Object.Containment.get_actor(data) do
      actor when is_binary(actor) and actor != "" -> conn
      _ -> json(conn, 400, "Activity actor is required")
    end
  end

  # A signature authenticates the actor, not the activity ID. Reject an ID on
  # another host before the receiver can store it under someone else's URL.
  # Some older peers omit the envelope ID, so those deliveries still reach the
  # receiver's normal validation path.
  defp require_activity_origin(%Plug.Conn{halted: true} = conn), do: conn

  defp require_activity_origin(%{body_params: %{"id" => id} = data} = conn)
       when is_binary(id) do
    if Pleroma.Object.Containment.contain_origin(id, data) == :ok or
         verified_derived_follow_accept?(conn) do
      conn
    else
      json(conn, 400, "Activity id and actor must share an origin")
    end
  end

  defp require_activity_origin(%{body_params: %{"id" => id}} = conn) when not is_nil(id),
    do: json(conn, 400, "Activity id must be a URL")

  defp require_activity_origin(conn), do: conn

  # Funkwhale derives Accept IDs from the original Follow IRI. Admit only the
  # exact suffix on a stored local Follow, signed directly by its target. The
  # receiver still owns Follow-state authorization and duplicate handling.
  defp verified_derived_follow_accept?(%{
         assigns: %{
           valid_signature: true,
           user: %User{local: false, is_active: true, ap_id: signer}
         },
         body_params: %{"type" => "Accept", "id" => id, "object" => reference} = data
       }) do
    with ^signer <- Pleroma.Object.Containment.get_actor(data),
         follow_id when is_binary(follow_id) <- follow_reference_id(reference),
         true <- id == follow_id <> "/accept",
         %Activity{
           local: true,
           data: %{"type" => "Follow", "actor" => follower, "object" => ^signer}
         } = follow <-
           Activity.get_by_ap_id(follow_id),
         %User{local: true, is_active: true} <- User.get_cached_by_ap_id(follower),
         true <- same_web_origin?(follow_id, follower),
         true <- matching_follow_reference?(reference, follow.data) do
      true
    else
      _ -> false
    end
  end

  defp verified_derived_follow_accept?(_conn), do: false

  defp follow_reference_id(id) when is_binary(id), do: id
  defp follow_reference_id(%{"type" => "Follow", "id" => id}) when is_binary(id), do: id
  defp follow_reference_id(_reference), do: nil

  defp matching_follow_reference?(id, %{"id" => id}) when is_binary(id), do: true

  defp matching_follow_reference?(
         %{"type" => "Follow", "id" => id, "actor" => actor, "object" => target},
         %{"id" => id, "actor" => actor, "object" => target}
       ),
       do: true

  defp matching_follow_reference?(_reference, _follow), do: false

  # If the actor is already known, accept the request into the normal receiver
  # path even when the signature did not verify. The worker may only need to
  # refresh a rotated remote key before validating the activity.
  defp known_actor?(%{body_params: data}) do
    case Pleroma.Object.Containment.get_actor(data) |> User.get_cached_by_ap_id() do
      %User{} -> true
      _ -> false
    end
  end

  defp filter_unknown_actor(conn) do
    conn = filter_activity_types(conn, :reject)

    if conn.halted do
      conn
    else
      filter_from_strangers(conn)
    end
  end

  # Unsigned first contact is useful for broad federation, but it must stay
  # narrow. Moderator-only group operations such as Add, Remove, and Lock remain
  # accepted when they are properly signed by a known actor.
  defp filter_from_strangers(%{body_params: %{"type" => type}} = conn) when is_binary(type) do
    if type in allowed_activity_types_from_strangers() do
      conn
    else
      json(conn, 400, "Invalid activity type for an unknown actor")
    end
  end

  defp filter_from_strangers(conn) do
    json(conn, 400, "Invalid activity type for an unknown actor")
  end

  # A remote account can disappear before its final Delete reaches this
  # server. When the actor has never existed locally, acknowledging the exact
  # actor-deletes-itself shape has no state-changing side effect. Doing so at
  # first contact also prevents the sender from retrying a harmless tombstone.
  defp unknown_actor_self_delete?(conn) do
    actor = body_value(conn, "actor")

    conn.method == "POST" and
      String.ends_with?(conn.request_path, "/inbox") and
      body_value(conn, "type") == "Delete" and
      body_value(conn, "object") == actor and
      is_binary(actor) and
      is_nil(User.get_cached_by_ap_id(actor))
  end

  defp acknowledge_unknown_actor_self_delete(conn) do
    Logger.info(
      "Acknowledging self-delete for unknown actor at inbox guard " <>
        "actor=#{inspect(log_value(body_value(conn, "actor")))} " <>
        "activity_id=#{inspect(log_value(body_value(conn, "id")))} " <>
        "request_path=#{inspect(conn.request_path)}"
    )

    conn
    |> put_resp_content_type("text/plain")
    |> send_resp(202, "Delete acknowledged for unknown actor")
    |> halt()
  end

  defp json(conn, status, resp) do
    Logger.info(
      "Inbox guard rejected request " <>
        "status=#{status} reason=#{inspect(resp)} " <>
        "actor=#{inspect(log_value(body_value(conn, "actor")))} " <>
        "activity_id=#{inspect(log_value(body_value(conn, "id")))} " <>
        "type=#{inspect(log_value(body_value(conn, "type")))} " <>
        "request_path=#{inspect(conn.request_path)}"
    )

    json_resp = Jason.encode!(resp)

    conn
    |> put_resp_content_type("application/json")
    |> resp(status, json_resp)
    |> halt()
  end

  defp body_value(%{body_params: params}, key) when is_map(params) do
    case Map.get(params, key) do
      %{"id" => value} -> value
      value -> value
    end
  end

  defp body_value(_conn, _key), do: nil

  defp log_value(value) when is_binary(value), do: String.slice(value, 0, 500)
  defp log_value(_value), do: nil
end

# end of inbox_guard_plug.ex
