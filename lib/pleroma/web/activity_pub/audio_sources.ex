# Project: Unfathomably BE
# File: audio_sources.ex
# Purpose: Describe bounded playback alternatives without fetching media.
# Responsibilities: Normalize Audio links and approved Funkwhale listen URLs.
# This file does not discover providers, grant playback access, or transcode.

defmodule Pleroma.Web.ActivityPub.AudioSources do
  alias Pleroma.Web.MediaProxy

  # Six playback attempts cover common codecs without turning one broken track
  # into an unbounded sequence of browser or proxy requests.
  @maximum_sources 6
  @maximum_candidates 32
  @maximum_url_bytes 4_096

  def from_references(references) do
    references
    |> List.wrap()
    |> Enum.take(@maximum_candidates)
    |> Enum.flat_map(&reference_sources/1)
    |> bounded_sources()
  end

  def from_funkwhale_track(track, index) when is_map(track) do
    sources =
      track["uploads"]
      |> List.wrap()
      |> Enum.take(@maximum_candidates)
      |> Enum.map(&funkwhale_upload_source(index, &1))
      |> Enum.reject(&is_nil/1)
      |> bounded_sources()

    sources =
      if sources == [] do
        case listen_url(index, track["listen_url"]) do
          nil -> []
          url -> [%{"url" => url, "media_type" => nil}]
        end
      else
        sources
      end

    add_mp3_fallback(sources, index)
  end

  def from_funkwhale_track(_track, _index), do: []

  @doc false
  def funkwhale_upload_source(index, upload) when is_map(upload) do
    with {:ok, _uuid} <- Ecto.UUID.cast(upload["uuid"]),
         type when is_binary(type) <- audio_type(upload["mimetype"]),
         url when is_binary(url) <- listen_url(index, upload["listen_url"]) do
      %{"url" => url, "media_type" => type}
    else
      _ -> nil
    end
  end

  def funkwhale_upload_source(_index, _upload), do: nil

  def for_browser(sources) do
    Enum.map(sources, fn source ->
      Map.update!(source, "url", &MediaProxy.browser_url/1)
    end)
  end

  defp reference_sources(reference) when is_map(reference) do
    type = audio_type(reference["mediaType"] || reference["mimeType"])

    if type || reference["type"] == "Audio" do
      (reference["url"] || reference["href"] || reference["id"])
      |> List.wrap()
      |> Enum.take(@maximum_sources)
      |> Enum.map(&reference_source(&1, type))
      |> Enum.reject(&is_nil/1)
    else
      []
    end
  end

  defp reference_sources(_reference), do: []

  defp reference_source(value, type) when is_binary(value) do
    case safe_url(value) do
      nil -> nil
      url -> %{"url" => url, "media_type" => type}
    end
  end

  defp reference_source(value, type) when is_map(value) do
    url = value["href"] || value["url"] || value["id"]
    declared_type = value["mediaType"] || value["mimeType"]
    nested_type = audio_type(declared_type)

    # AttachmentValidator produces one Link layer, not arbitrary recursive
    # object references. An explicit non-audio type must not inherit audio.
    if is_binary(url) and
         (declared_type in [nil, "application/octet-stream"] or nested_type != nil) do
      reference_source(url, nested_type || type)
    end
  end

  defp reference_source(_value, _type), do: nil

  defp audio_type(value) when is_binary(value) and byte_size(value) <= 160 do
    if String.valid?(value) and not Regex.match?(~r/[\x00-\x1f\x7f]/, value) do
      value = value |> String.trim() |> String.downcase()
      if String.starts_with?(value, "audio/"), do: value
    end
  end

  defp audio_type(_value), do: nil

  defp safe_url(value) when is_binary(value) and byte_size(value) <= @maximum_url_bytes do
    with true <- String.valid?(value),
         false <- String.contains?(value, "\\"),
         {:ok, %URI{scheme: scheme, host: host, userinfo: nil, port: port}} <- URI.new(value),
         true <- scheme in ["https", "http"] and is_binary(host) and host != "",
         true <- is_integer(port) and port in 1..65_535 do
      value
    else
      _ -> nil
    end
  end

  defp safe_url(_value), do: nil

  # Catalog playback is an explicit request to an operator-approved provider.
  # Relative and absolute listen URLs must retain that provider's authority;
  # protocol-relative URLs must not silently select another server.
  defp listen_url(index, value) when is_binary(value) do
    with index when is_binary(index) <- safe_url(index),
         true <- byte_size(value) <= @maximum_url_bytes and String.valid?(value),
         false <- String.starts_with?(value, "//") or String.contains?(value, "\\"),
         {:ok, base} <- URI.new(index),
         {:ok, reference} <- URI.new(value),
         resolved <- URI.merge(base, reference),
         true <- same_origin?(base, resolved),
         url when is_binary(url) <- resolved |> URI.to_string() |> safe_url() do
      url
    else
      _ -> nil
    end
  end

  defp listen_url(_index, _value), do: nil

  defp same_origin?(base, resolved) do
    {base.scheme, base.host, base.port} == {resolved.scheme, resolved.host, resolved.port}
  end

  # Funkwhale's own player uses `to=mp3` on its listen API. Never invent this
  # query for generic ActivityStreams links or an arbitrary storage/CDN URL.
  defp add_mp3_fallback([first | _] = sources, index) do
    has_mp3 = Enum.any?(sources, &String.starts_with?(&1["media_type"] || "", "audio/mpeg"))
    uri = URI.new!(first["url"])

    if (not has_mp3 and listen_url(index, first["url"])) &&
         String.starts_with?(uri.path || "", ["/api/v1/listen/", "/api/v2/listen/"]) do
      query = URI.decode_query(uri.query || "")
      url = %{uri | query: query |> Map.put("to", "mp3") |> URI.encode_query()} |> URI.to_string()

      (Enum.take(sources, @maximum_sources - 1) ++
         [%{"url" => url, "media_type" => "audio/mpeg"}])
      |> bounded_sources()
    else
      sources
    end
  rescue
    ArgumentError -> sources
  end

  defp add_mp3_fallback(sources, _index), do: sources

  defp bounded_sources(sources) do
    sources
    |> Enum.uniq_by(& &1["url"])
    |> Enum.take(@maximum_sources)
  end
end

# end of audio_sources.ex
