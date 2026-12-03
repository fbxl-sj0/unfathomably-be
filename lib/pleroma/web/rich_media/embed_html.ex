# Unfathomably oEmbed boundary
# File: embed_html.ex
# Purpose: Reduce untrusted player HTML to one isolated HTTP(S) iframe.
# Owns structural/URL/attribute validation, not provider trust or DNS fetching.
# No scripts, siblings, srcdoc or provider-name exceptions are retained.

defmodule Pleroma.Web.RichMedia.EmbedHTML do
  alias Pleroma.HTTP.PublicAddress

  @maximum_html_bytes 100_000

  def sanitize(html) when is_binary(html) and byte_size(html) <= @maximum_html_bytes do
    with true <- String.valid?(html),
         {:ok, document} <- Floki.parse_fragment(html),
         [{"iframe", attributes, _children}] <- Floki.find(document, "iframe"),
         [source] <- for({"src", value} <- attributes, do: value),
         {:ok, source} <- frame_url(source) do
      dimensions =
        for name <- ["width", "height"],
            value = attribute(attributes, name),
            valid_dimension?(value),
            do: {name, value}

      fullscreen =
        if attribute(attributes, "allowfullscreen") != nil,
          do: [{"allowfullscreen", ""}],
          else: []

      policy = [{"src", source}, {"sandbox", "allow-scripts"}, {"referrerpolicy", "no-referrer"}]
      Floki.raw_html([{"iframe", policy ++ dimensions ++ fullscreen, []}])
    else
      _ -> ""
    end
  rescue
    ArgumentError -> ""
  end

  def sanitize(_html), do: ""

  defp frame_url(source) when is_binary(source) and byte_size(source) <= 4_096 do
    source = String.trim(source)
    source = if String.starts_with?(source, "//"), do: "https:" <> source, else: source

    with false <- Regex.match?(~r/[\x00-\x20\x7F\\]/u, source),
         {:ok, %URI{scheme: scheme, host: host, userinfo: nil} = uri} when is_binary(host) <-
           URI.new(source),
         scheme when scheme in ["http", "https"] <- String.downcase(scheme || ""),
         port when is_integer(port) and port in 1..65_535 <-
           uri.port || if(scheme == "https", do: 443, else: 80),
         true <- remote_literal_or_name?(host) do
      {:ok, URI.to_string(%URI{uri | scheme: scheme, host: String.downcase(host), port: port})}
    else
      _ -> :error
    end
  end

  defp frame_url(_source), do: :error

  # Rendering a cached card must not perform synchronous DNS. Literal IPs use
  # the central address policy; names are only checked syntactically here.
  # Browser DNS and peer identity are not proved by accepting an embed URL.
  defp remote_literal_or_name?(host) do
    host = host |> String.downcase() |> String.trim_trailing(".")

    case :inet.parse_address(String.to_charlist(host)) do
      {:ok, address} when tuple_size(address) == 4 ->
        host == to_string(:inet.ntoa(address)) and PublicAddress.public_ip_address?(address)

      {:ok, address} ->
        PublicAddress.public_ip_address?(address)

      _ ->
        String.contains?(host, ".") and not String.contains?(host, "%") and
          host != "localhost" and
          not String.ends_with?(host, [".localhost", ".local", ".internal"]) and
          not Regex.match?(~r/(?:\A|\.)(?:[0-9]+|0x[0-9a-f]+)\z/i, host)
    end
  end

  defp attribute(attributes, name),
    do: Enum.find_value(attributes, fn {key, value} -> if key == name, do: value end)

  defp valid_dimension?("100%"), do: true

  defp valid_dimension?(value) when is_binary(value) do
    case Integer.parse(value) do
      {number, ""} when number in 1..4_096 -> true
      _ -> false
    end
  end

  defp valid_dimension?(_), do: false
end

# end of embed_html.ex
