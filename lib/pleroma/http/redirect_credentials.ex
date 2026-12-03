# Project: Unfathomably BE
# File: redirect_credentials.ex
# Purpose: Keep request credentials bound to the normalized HTTP origin.
# Responsibilities: normalize redirect origins and filter origin-bound headers.
# This file intentionally does not validate destination addresses; PublicAddress owns that policy.

defmodule Pleroma.HTTP.RedirectCredentials do
  @moduledoc false
  @behaviour Tesla.Middleware

  @origin_option :pleroma_http_redirect_origin
  @origin_bound_headers ~w(authorization cookie origin proxy-authorization referer)
  # Strip the original signature and its digest before handing a foreign hop
  # to the next middleware. A per-hop signer can then supply fresh headers.
  @redirect_bound_headers @origin_bound_headers ++
                            ~w(host signature signature-input digest content-digest)

  @impl Tesla.Middleware
  def call(%Tesla.Env{} = env, next, _options) do
    case Keyword.get(env.opts, @origin_option) do
      state when is_map(state) ->
        env = if same_origin?(state, env.url), do: env, else: strip_credentials(env)
        Tesla.run(env, next)

      _ ->
        Tesla.run(env, next)
    end
  end

  def origin(url) when is_binary(url) do
    case URI.parse(url) do
      %URI{scheme: scheme, host: host} = uri when is_binary(scheme) and is_binary(host) ->
        scheme = String.downcase(scheme)

        with true <- scheme in ["http", "https"],
             {:ok, normalized_host} <- normalize_host(host) do
          {scheme, normalized_host, uri.port || default_port(scheme)}
        else
          _ -> nil
        end

      _ ->
        nil
    end
  rescue
    _ -> nil
  catch
    _kind, _reason -> nil
  end

  def origin(_url), do: nil

  def capture_origin_headers(headers) when is_list(headers) do
    Enum.filter(headers, fn {name, _value} ->
      String.downcase(to_string(name)) in @origin_bound_headers
    end)
  end

  def prepare_redirect(%Tesla.Env{} = env, state, original_headers) do
    if same_origin?(state, env.url) do
      restore_origin_headers(env, original_headers)
    else
      strip_origin_headers(env)
    end
  end

  defp same_origin?(%{origin: origin}, url) when not is_nil(origin), do: origin == origin(url)
  defp same_origin?(%{origin: nil, initial_url: initial_url}, initial_url), do: true
  defp same_origin?(_state, _url), do: false

  defp restore_origin_headers(env, original_headers) do
    original_names = MapSet.new(Enum.map(original_headers, &header_name/1))

    headers =
      Enum.reject(env.headers, fn header ->
        MapSet.member?(original_names, header_name(header))
      end)

    %{env | headers: headers ++ original_headers}
  end

  defp strip_origin_headers(env) do
    strip_headers(env, @redirect_bound_headers)
  end

  defp strip_credentials(env) do
    strip_headers(env, @origin_bound_headers)
  end

  defp strip_headers(env, names) do
    headers = Enum.reject(env.headers, fn header -> header_name(header) in names end)

    %{env | headers: headers}
  end

  defp header_name({name, _value}), do: name |> to_string() |> String.downcase()

  defp normalize_host(host) do
    host = host |> String.downcase() |> String.trim_trailing(".")

    if host == "" do
      nil
    else
      case :inet.parse_address(String.to_charlist(host)) do
        {:ok, address} -> {:ok, {:ip, address}}
        {:error, :einval} -> normalize_dns_host(host)
        _ -> nil
      end
    end
  rescue
    _ -> nil
  catch
    _kind, _reason -> nil
  end

  defp normalize_dns_host(host) do
    normalized =
      host |> String.to_charlist() |> :idna.encode() |> to_string() |> String.downcase()

    {:ok, {:dns, normalized}}
  rescue
    _ -> nil
  catch
    _kind, _reason -> nil
  end

  defp default_port("http"), do: 80
  defp default_port("https"), do: 443
end

defmodule Pleroma.HTTP.FollowRedirects do
  @moduledoc false
  @behaviour Tesla.Middleware

  @origin_option :pleroma_http_redirect_origin

  @impl Tesla.Middleware
  def call(%Tesla.Env{} = env, next, options) do
    state = %{origin: Pleroma.HTTP.RedirectCredentials.origin(env.url), initial_url: env.url}
    original_headers = Pleroma.HTTP.RedirectCredentials.capture_origin_headers(env.headers)
    env = Tesla.put_opt(env, @origin_option, state)

    secured_next = [
      {:fn,
       fn hop_env ->
         hop_env =
           Pleroma.HTTP.RedirectCredentials.prepare_redirect(hop_env, state, original_headers)

         Tesla.run(hop_env, next)
       end}
    ]

    Tesla.Middleware.FollowRedirects.call(env, secured_next, options)
  end
end

# end of redirect_credentials.ex
