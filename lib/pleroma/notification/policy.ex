# Project: Unfathomably BE notification delivery authorization
# File: policy.ex
# Purpose: Authorize queued notification delivery against the current recipient.
# Responsibilities: Active local ownership and runtime report privilege checks.
# This file does not render payloads, deliver messages, or delete report history.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Notification.Policy do
  alias Pleroma.Notification
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.User.Privileges

  @spec authorize_delivery(Notification.t() | map()) ::
          {:ok, User.t()} | {:cancel, atom()}
  def authorize_delivery(%{user_id: user_id} = notification)
      when is_binary(user_id) and byte_size(user_id) > 0 do
    # Delivery outlives the request and can execute on another HA node. Cached
    # session/preload role flags are not authority here: read the shared database
    # at each consumption boundary and then apply the runtime configured policy.
    case Repo.get(User, user_id) do
      %User{local: true, is_active: true} = user ->
        if report?(notification) and not Privileges.permitted?(user, :reports_manage_reports) do
          {:cancel, :report_privilege_revoked}
        else
          {:ok, user}
        end

      _ ->
        {:cancel, :notification_recipient_unavailable}
    end
  rescue
    Ecto.Query.CastError -> {:cancel, :notification_recipient_unavailable}
    Ecto.CastError -> {:cancel, :notification_recipient_unavailable}
  end

  def authorize_delivery(_notification), do: {:cancel, :notification_recipient_unavailable}

  defp report?(%{type: "pleroma:report"}), do: true
  defp report?(%{activity: %{data: %{"type" => "Flag"}}}), do: true
  defp report?(_notification), do: false
end

# End of policy.ex
