# Unfathomably Web Push HTTP boundary
# File: web_push.ex
# Purpose: enforce HTTPS and public-address policy for subscription delivery.
# This module does not encrypt messages, manage subscriptions or schedule retries.
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.HTTP.WebPush do
  @moduledoc false

  def post(url, payload, headers, options \\ [])

  def post(url, payload, headers, options) when is_binary(url) and byte_size(url) <= 2_048 do
    # A subscription endpoint is user-controlled. Keep the public-address
    # policy active here as a second boundary in case an old database row
    # predates endpoint validation or a public host later changes DNS answers.
    with {:ok, %URI{scheme: "https", host: host, userinfo: nil, port: port}}
         when is_binary(host) and host != "" and is_integer(port) and port in 1..65_535 <-
           URI.new(url) do
      Pleroma.HTTP.post(
        url,
        payload,
        Map.to_list(headers),
        Keyword.put(options, :public_only, true)
      )
    else
      _ -> {:error, :invalid_push_endpoint}
    end
  end

  def post(_url, _payload, _headers, _options), do: {:error, :invalid_push_endpoint}
end

# end of web_push.ex
