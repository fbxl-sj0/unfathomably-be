# Project: Unfathomably public HTTP transport
# File: public_request.ex
# Purpose: Prepare a transport-neutral request using the existing dial policy.
# Responsibilities: Final URI admission, pinned address, origin headers and TLS.
# Does not open sockets, choose federation semantics or own connection pools.
defmodule Pleroma.HTTP.PublicRequest do
  alias Pleroma.HTTP.Adapter.Hackney
  require Record

  Record.defrecordp(
    :request_url,
    :hackney_url,
    Record.extract(:hackney_url, from_lib: "hackney/include/hackney_lib.hrl")
  )

  def prepare(env, options) do
    # Keep the dependency's URL record inside this boundary. Both adapters use
    # the same final admission/proxy/TLS policy rather than evolving copies.
    options = options |> tls_options() |> Keyword.put(:public_only, true)

    with {:ok, options} <- Hackney.protect_options(options) do
      request = %{
        url: :hackney_url.parse_url(Tesla.build_url(env)),
        options: options,
        headers: env.headers
      }

      Hackney.guard(request, fn admitted -> {:ok, build_plan(admitted, env)} end)
    end
  rescue
    ArgumentError -> {:error, :invalid_public_request}
  end

  defp tls_options(options) do
    ssl_options = Keyword.get(options, :ssl_options, [])
    transport_opts = Keyword.get(options, :transport_opts, [])

    if Keyword.keyword?(ssl_options) and Keyword.keyword?(transport_opts) do
      # Finch supplies a normalized CA list even when the caller did not set
      # one. A request's explicit trust input replaces that list before the
      # shared TLS policy filters and validates it. Keep both inputs if the
      # caller itself supplied both, so the ambiguity is still rejected.
      transport_opts =
        if Keyword.has_key?(ssl_options, :cacerts) or Keyword.has_key?(ssl_options, :cacertfile) do
          Keyword.drop(transport_opts, [:cacerts, :cacertfile])
        else
          transport_opts
        end

      Keyword.put(options, :ssl_options, Keyword.merge(transport_opts, ssl_options))
    else
      options
    end
  end

  defp build_plan(request, env) do
    uri = URI.parse(env.url)
    tls = Keyword.get(request.options, :ssl_options, [])

    hostname =
      case Keyword.get(tls, :server_name_indication) do
        name when is_list(name) -> List.to_string(name)
        _ -> uri.host
      end

    host = request.url |> request_url(:host) |> to_string()
    host = host |> String.trim_leading("[") |> String.trim_trailing("]")

    %{
      uri: uri,
      hostname: hostname,
      dial_host: host,
      headers: request.headers,
      tls_options: tls,
      proxy: Keyword.get(request.options, :proxy, false)
    }
  end
end

# end of public_request.ex
