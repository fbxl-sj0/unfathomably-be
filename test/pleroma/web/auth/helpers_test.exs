# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: helpers_test.exs
# Purpose: Check the credential boundary shared by browser and OAuth logins.
# Responsibilities: Reject empty or malformed credentials before LDAP binding.
# This file intentionally does not connect to an LDAP server.

defmodule Pleroma.Web.Auth.HelpersTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.Auth.Helpers

  test "accepts nonempty browser and OAuth password credentials" do
    assert {:ok, {"alice", "secret"}} =
             Helpers.fetch_credentials(%{
               "authorization" => %{"name" => "alice", "password" => "secret"}
             })

    assert {:ok, {"alice", "secret"}} =
             Helpers.fetch_credentials(%{
               "grant_type" => "password",
               "username" => "alice",
               "password" => "secret"
             })
  end

  test "rejects empty passwords on both login paths" do
    assert {:error, :invalid_credentials} =
             Helpers.fetch_credentials(%{
               "authorization" => %{"name" => "alice", "password" => ""}
             })

    assert {:error, :invalid_credentials} =
             Helpers.fetch_credentials(%{
               "grant_type" => "password",
               "username" => "alice",
               "password" => ""
             })
  end

  test "rejects empty names and non-string credentials" do
    assert {:error, :invalid_credentials} =
             Helpers.fetch_credentials(%{
               "authorization" => %{"name" => "", "password" => "secret"}
             })

    assert {:error, :invalid_credentials} =
             Helpers.fetch_credentials(%{
               "grant_type" => "password",
               "username" => "alice",
               "password" => nil
             })
  end
end

# end of helpers_test.exs
