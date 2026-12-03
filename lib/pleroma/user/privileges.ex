# Project: Unfathomably BE staff authorization
# File: privileges.ex
# Purpose: Share runtime staff privilege policy across HTTP and background delivery.
# Responsibilities: Local active-account checks and safe configured role membership.
# This file does not authenticate requests, query users, or deliver notifications.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.User.Privileges do
  @moduledoc "Shared runtime staff privilege policy."

  alias Pleroma.Config
  alias Pleroma.User

  @spec role?(atom(), atom()) :: boolean()
  def role?(role, privilege)
      when role in [:admin_privileges, :moderator_privileges] and is_atom(privilege) do
    # Runtime policy can change after a notification was persisted. A missing or
    # malformed list must fail closed without breaking report creation or reads.
    case Config.get([:instance, role], []) do
      privileges when is_list(privileges) -> privilege in privileges
      _ -> false
    end
  end

  def role?(_role, _privilege), do: false

  @spec permitted?(User.t(), atom()) :: boolean()
  def permitted?(%User{local: true, is_active: true} = user, privilege) do
    (user.is_admin == true and role?(:admin_privileges, privilege)) or
      (user.is_moderator == true and role?(:moderator_privileges, privilege))
  end

  def permitted?(_user, _privilege), do: false
end

# End of privileges.ex
