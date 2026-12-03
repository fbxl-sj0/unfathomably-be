# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: token/utils.ex
# Owns bounded credential decoding and client lookup, not grant authorization.

defmodule Pleroma.Web.OAuth.Token.Utils do
  @moduledoc """
  Auxiliary functions for dealing with tokens.
  """

  alias Pleroma.Repo
  alias Pleroma.Web.OAuth.App

  # Keep room for migrated opaque tokens without passing request-sized or
  # PostgreSQL-invalid text into indexed credential lookups.
  @maximum_token_bytes 8_192

  @spec valid_token_value?(term()) :: boolean()
  def valid_token_value?(value) do
    is_binary(value) and byte_size(value) in 1..@maximum_token_bytes and String.valid?(value) and
      not Regex.match?(~r/[\x00-\x20\x7F]/u, value)
  end

  @doc "Fetch app by client credentials from request"
  @spec fetch_app(Plug.Conn.t()) :: {:ok, App.t()} | {:error, :not_found}
  def fetch_app(conn) do
    res =
      conn
      |> fetch_client_credentials()
      |> fetch_client

    case res do
      %App{} = app -> {:ok, app}
      _ -> {:error, :not_found}
    end
  end

  defp fetch_client({id, secret}) when is_binary(id) and is_binary(secret) do
    with true <- valid_token_value?(id),
         true <- byte_size(secret) <= @maximum_token_bytes,
         %App{} = app <- Repo.get_by(App, client_id: id),
         true <- App.client_secret_matches?(app, secret) do
      app
    else
      _ -> nil
    end
  end

  defp fetch_client({_id, _secret}), do: nil

  defp fetch_client_credentials(conn) do
    # Per RFC 6749, HTTP Basic is preferred to body params
    with ["Basic " <> encoded] <- Plug.Conn.get_req_header(conn, "authorization"),
         {:ok, decoded} <- Base.decode64(encoded),
         [id, secret] <-
           Enum.map(
             String.split(decoded, ":"),
             fn s -> URI.decode_www_form(s) end
           ) do
      {id, secret}
    else
      _ -> {conn.params["client_id"], conn.params["client_secret"]}
    end
  end

  @doc "convert token inserted_at to unix timestamp"
  def format_created_at(%{inserted_at: inserted_at} = _token) do
    inserted_at
    |> DateTime.from_naive!("Etc/UTC")
    |> DateTime.to_unix()
  end

  @doc false
  @spec generate_token(keyword()) :: binary()
  def generate_token(opts \\ []) do
    opts
    |> Keyword.get(:size, 32)
    |> Pleroma.Crypto.Random.urlsafe_bytes()
  end

  # Legacy clients may encode an already parsed authorization code again.
  # Preserve that compatibility without raising on malformed wire values.
  @spec fix_padding(term()) :: String.t() | nil
  def fix_padding(token) do
    with true <- valid_token_value?(token),
         false <- Regex.match?(~r/%(?![0-9A-Fa-f]{2})/, token),
         {:ok, decoded} <- token |> URI.decode() |> Base.url_decode64(padding: false),
         true <- byte_size(decoded) > 0 do
      Base.url_encode64(decoded, padding: false)
    else
      _ -> nil
    end
  end
end

# end of token/utils.ex
