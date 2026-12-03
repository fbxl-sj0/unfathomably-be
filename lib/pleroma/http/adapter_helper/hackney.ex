# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably outbound HTTP
# File: adapter_helper/hackney.ex
# Purpose: Select Hackney options for a request URI and caller policy.
# Responsibilities: Merge adapter settings, redirects, TLS defaults and proxy.
# Does not resolve destinations, dispatch requests or own response bodies.

defmodule Pleroma.HTTP.AdapterHelper.Hackney do
  @behaviour Pleroma.HTTP.AdapterHelper

  @defaults [
    follow_redirect: true,
    force_redirect: true
  ]

  @spec options(keyword(), URI.t()) :: keyword()
  def options(connection_opts \\ [], %URI{} = uri) do
    proxy = Pleroma.Config.get([:http, :proxy_url])

    config_opts = Pleroma.Config.get([:http, :adapter], [])

    @defaults
    |> Keyword.merge(config_opts)
    |> Keyword.merge(connection_opts)
    |> add_scheme_opts(uri)
    |> maybe_add_with_body()
    |> maybe_disable_native_redirects()
    |> Pleroma.HTTP.AdapterHelper.maybe_add_proxy(proxy)
  end

  # Tesla's FollowRedirects re-runs the public-address middleware for each
  # hop. Hackney's own redirect handling bypasses that check entirely.
  defp maybe_disable_native_redirects(opts) do
    if opts[:public_only] == true do
      opts
      |> Keyword.put(:follow_redirect, false)
      |> Keyword.put(:force_redirect, false)
    else
      opts
    end
  end

  defp add_scheme_opts(opts, %URI{scheme: "https"}) do
    Keyword.update(
      opts,
      :ssl_options,
      Pleroma.HTTP.TLS.ssl_options(),
      &Pleroma.HTTP.TLS.ssl_options/1
    )
  end

  defp add_scheme_opts(opts, _), do: opts

  defp maybe_add_with_body(opts) do
    if opts[:max_body] do
      Keyword.put(opts, :with_body, true)
    else
      opts
    end
  end
end

# end of adapter_helper/hackney.ex
