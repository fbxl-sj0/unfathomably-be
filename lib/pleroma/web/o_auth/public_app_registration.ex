# Unfathomably Backend - OAuth public app registration
# File: public_app_registration.ex
# Purpose: create credentials for unauthenticated OAuth client registrations.
# Responsibility: never reuse credentials based on a caller-supplied client name.
# This file does not authorize users or exchange OAuth tokens.

defmodule Pleroma.Web.OAuth.PublicAppRegistration do
  @moduledoc """
  Registers a fresh OAuth client for each public app registration request.

  A client name is not proof of ownership. Looking up an app by name here
  would disclose its client secret to an unrelated caller.
  """

  alias Pleroma.Web.OAuth.App

  def register(attrs, scopes) do
    attrs
    |> Map.put(:scopes, scopes)
    |> App.create()
  end
end

# end of public_app_registration.ex
