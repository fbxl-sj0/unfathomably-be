# Unfathomably BE
# ----------------
#
# File: infrastructure_alert_controller.ex
#
# Purpose:
#   Accept tightly authenticated HA state transitions from private proxy nodes.
#
# Responsibilities:
#   - require an exact proxy source address and constant-time bearer token
#   - validate proxy names and Keepalived states against local configuration
#   - convert only MASTER and FAULT transitions into administrator alert events
#
# This file intentionally does NOT accept arbitrary messages, execute failover,
# expose the shared token, or trust public forwarded-address headers by itself.

defmodule Pleroma.Web.InfrastructureAlertController do
  use Pleroma.Web, :controller

  alias Pleroma.AdminAlertNotifier
  alias Pleroma.Config

  @states ~w(MASTER BACKUP FAULT)

  def create(conn, params) do
    with true <- authorized?(conn),
         {:ok, event} <- validate_event(params),
         :ok <- dispatch(event) do
      conn
      |> put_status(:accepted)
      |> json(%{accepted: true})
    else
      false ->
        send_resp(conn, :not_found, "")

      {:error, :invalid_event} ->
        conn
        |> put_status(:bad_request)
        |> json(%{error: "Invalid infrastructure event"})

      {:error, _reason} ->
        conn
        |> put_status(:service_unavailable)
        |> json(%{error: "Alert queue unavailable"})
    end
  end

  defp authorized?(conn) do
    configured_token = config(:infrastructure_token, nil)
    allowed_sources = config(:infrastructure_sources, []) |> List.wrap()

    with token when is_binary(token) and byte_size(token) >= 32 <- configured_token,
         source when is_binary(source) <- remote_ip(conn),
         true <- source in allowed_sources,
         ["Bearer " <> supplied_token] <- get_req_header(conn, "authorization"),
         true <- byte_size(supplied_token) == byte_size(token) do
      Plug.Crypto.secure_compare(supplied_token, token)
    else
      _error -> false
    end
  end

  defp validate_event(
         %{
           "event" => "proxy_state",
           "node" => node,
           "state" => state
         } = params
       )
       when is_binary(node) and state in @states do
    planned = Map.get(params, "planned", false)
    allowed_nodes = config(:infrastructure_nodes, []) |> List.wrap()

    if node in allowed_nodes and is_boolean(planned) do
      {:ok, %{node: node, planned: planned, state: state}}
    else
      {:error, :invalid_event}
    end
  end

  defp validate_event(_params), do: {:error, :invalid_event}

  defp dispatch(%{planned: true}), do: :ok
  defp dispatch(%{state: "BACKUP"}), do: :ok

  defp dispatch(%{node: node, state: "MASTER"}) do
    AdminAlertNotifier.notify_event(:public_proxy_owner_changed, %{owner: node})
  end

  defp dispatch(%{node: node, state: "FAULT"}) do
    AdminAlertNotifier.notify_event(:public_proxy_fault, %{proxy: node})
  end

  defp remote_ip(%{remote_ip: address}) when is_tuple(address) do
    address
    |> :inet.ntoa()
    |> List.to_string()
  rescue
    _error -> nil
  end

  defp remote_ip(_conn), do: nil

  defp config(key, default), do: Config.get([AdminAlertNotifier, key], default)
end

# end of infrastructure_alert_controller.ex
