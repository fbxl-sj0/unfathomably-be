# Project: Unfathomably BE staff privilege regression coverage
# File: privileges_test.exs
# Purpose: Exercise runtime policy and local-only account activity tracking.
# Responsibilities: Role changes, malformed policy, and remote/inactive boundaries.
# This file does not create production accounts or test background queue delivery.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.User.PrivilegesTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.User
  alias Pleroma.User.Privileges
  alias Pleroma.Web.Plugs.EnsurePrivilegedPlug
  alias Pleroma.Web.Plugs.UserTrackingPlug

  import Mock
  import Plug.Conn, only: [assign: 3]

  setup do
    clear_config([:instance, :admin_privileges], [:reports_manage_reports])
    clear_config([:instance, :moderator_privileges], [:reports_manage_reports])
    :ok
  end

  test "role grants follow runtime configuration rather than a compiled snapshot" do
    user = %User{local: true, is_active: true, is_admin: true}
    assert Privileges.permitted?(user, :reports_manage_reports)
    clear_config([:instance, :admin_privileges], [])
    refute Privileges.permitted?(user, :reports_manage_reports)
  end

  test "a malformed role does not remove a separate valid moderator grant" do
    clear_config([:instance, :admin_privileges], "reports_manage_reports")
    user = %User{local: true, is_active: true, is_admin: true, is_moderator: true}
    assert Privileges.permitted?(user, :reports_manage_reports)
  end

  test "malformed configuration fails closed without enumerating non-lists" do
    for malformed <- [nil, "reports_manage_reports", %{reports_manage_reports: true}] do
      clear_config([:instance, :admin_privileges], malformed)
      refute Privileges.role?(:admin_privileges, :reports_manage_reports)
    end
  end

  test "unknown roles and non-atom privilege inputs do not grant access" do
    refute Privileges.role?(:unknown_role, :reports_manage_reports)
    refute Privileges.role?(:admin_privileges, "reports_manage_reports")
  end

  test "remote and inactive staff are not local privileged accounts" do
    refute Privileges.permitted?(
             %User{local: false, is_active: true, is_admin: true},
             :reports_manage_reports
           )

    refute Privileges.permitted?(
             %User{local: true, is_active: false, is_admin: true},
             :reports_manage_reports
           )
  end

  test "ordinary accounts do not inherit configured staff grants" do
    refute Privileges.permitted?(%User{local: true, is_active: true}, :reports_manage_reports)
    refute Privileges.permitted?(nil, :reports_manage_reports)
  end

  test "the HTTP policy check preserves the remote-account boundary" do
    refute EnsurePrivilegedPlug.privileged?(
             %User{local: false, is_active: true, is_admin: true},
             :reports_manage_reports
           )

    assert EnsurePrivilegedPlug.privileged?(
             %User{local: true, is_active: true, is_admin: true},
             :reports_manage_reports
           )
  end

  test "remote account assignments never invoke local activity tracking" do
    user = %User{id: "fixture-remote", local: false, is_active: true}
    conn = Plug.Test.conn(:get, "/") |> assign(:user, user)

    with_mock User, update_last_active_at: fn _ -> raise "remote tracking lookup" end do
      assert UserTrackingPlug.call(conn, []) == conn
    end
  end

  test "inactive local accounts are not refreshed by activity tracking" do
    user = %User{id: "fixture-inactive", local: true, is_active: false}
    conn = Plug.Test.conn(:get, "/") |> assign(:user, user)

    with_mock User, update_last_active_at: fn _ -> raise "inactive tracking lookup" end do
      assert UserTrackingPlug.call(conn, []) == conn
    end
  end

  test "an active local account can still refresh its connection assignment" do
    user = %User{id: "fixture-local", local: true, is_active: true, last_active_at: nil}
    updated = %{user | last_active_at: NaiveDateTime.utc_now()}
    conn = Plug.Test.conn(:get, "/") |> assign(:user, user)

    with_mock User, update_last_active_at: fn ^user -> {:ok, updated} end do
      assert UserTrackingPlug.call(conn, []).assigns.user == updated
    end
  end

  test "recently active local accounts retain the bounded update cadence" do
    user = %User{
      id: "fixture-recent",
      local: true,
      is_active: true,
      last_active_at: NaiveDateTime.utc_now()
    }

    conn = Plug.Test.conn(:get, "/") |> assign(:user, user)

    with_mock User, update_last_active_at: fn _ -> raise "premature activity update" end do
      assert UserTrackingPlug.call(conn, []) == conn
    end
  end
end

# End of privileges_test.exs
