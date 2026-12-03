# Project: Unfathomably HTTP safety
# File: allowed_ports.ex
# Purpose: Restrict selected HTTP fetches to approved destination ports.
# Responsibilities: Enforce default and explicitly configured port policy.
# Does not contain DNS/IP policy, redirect handling, or global pool policy.
defmodule Pleroma.Tesla.Middleware.AllowedPorts do
  @moduledoc """
  Restricts HTTP requests to standard ports and explicit operator exceptions.

  Place this middleware after redirect handling so every redirect destination
  is checked before its adapter request is issued.
  """

  @standard_ports [80, 443]
  @minimum_port 1
  @maximum_port 65_535

  def call(%Tesla.Env{url: url} = env, next, options) do
    allowed_ports = @standard_ports ++ valid_ports(Keyword.get(options, :additional_ports, []))

    case destination_port(url) do
      {:ok, port} ->
        if port in allowed_ports do
          Tesla.run(env, next)
        else
          {:error, :disallowed_destination_port}
        end

      _ ->
        {:error, :disallowed_destination_port}
    end
  end

  defp destination_port(url) when is_binary(url) do
    try do
      case URI.parse(url) do
        %URI{scheme: "http", host: host, port: port} when is_binary(host) ->
          {:ok, port || 80}

        %URI{scheme: "https", host: host, port: port} when is_binary(host) ->
          {:ok, port || 443}

        _ ->
          :error
      end
    rescue
      _ -> :error
    end
  end

  defp destination_port(_url), do: :error

  defp valid_ports(ports) when is_list(ports) do
    Enum.filter(ports, fn port ->
      is_integer(port) and port >= @minimum_port and port <= @maximum_port
    end)
  end

  defp valid_ports(_ports), do: []
end

# end of allowed_ports.ex
