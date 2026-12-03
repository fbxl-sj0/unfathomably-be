# Unfathomably Manyfold model preview
# ------------------------------------
#
# File: manyfold_model_preview.ex
#
# Purpose:
#   Resolve one public Manyfold model page to a directly previewable model file.
#
# Responsibilities:
#   - require a matching public 3DModel actor already stored locally
#   - fetch only the bounded public page associated with that actor
#   - extract one same-origin STL, OBJ, or PLY file exposed by Manyfold
#   - leave the geometry transfer between Manyfold and the requesting browser
#
# This file intentionally does not proxy model files, follow redirects, fetch
# arbitrary URLs, retain remote HTML, or bypass Manyfold permissions.

defmodule Pleroma.Web.ActivityPub.ManyfoldModelPreview do
  require Logger

  alias Pleroma.HTTP
  alias Pleroma.User

  require Pleroma.Constants

  @maximum_body_bytes 1_048_576
  @maximum_cards 8
  @request_timeout 5_000
  @model_path ~r{\A/models/([A-Za-z0-9_-]+)/?\z}

  def fetch(source_url) do
    with {:ok, source_uri, model_id} <- model_source(source_url),
         %User{} = actor <- User.get_by_nickname("#{model_id}@#{source_uri.host}"),
         true <- public_model_actor?(actor, source_uri, model_id),
         {:ok, body} <- fetch_page(source_url),
         {:ok, preview} <- parse_html(body, source_url) do
      {:ok, preview}
    else
      nil -> {:error, :not_found}
      false -> {:error, :not_found}
      {:error, _reason} = error -> error
    end
  end

  def parse_html(body, source_url)
      when is_binary(body) and byte_size(body) <= @maximum_body_bytes do
    case model_source(source_url) do
      {:ok, source_uri, model_id} -> parse_document(body, source_uri, model_id)
      _error -> {:error, :not_found}
    end
  end

  def parse_html(_body, _source_url), do: {:error, :not_found}

  defp parse_document(body, source_uri, model_id) do
    case Floki.parse_document(body) do
      {:ok, document} ->
        case find_preview(document, source_uri, model_id) do
          preview when is_map(preview) -> {:ok, preview}
          _not_found -> {:error, :not_found}
        end

      {:error, reason} ->
        Logger.debug("Manyfold model preview HTML could not be parsed", reason: inspect(reason))
        {:error, :not_found}
    end
  end

  defp public_model_actor?(actor, source_uri, model_id) do
    extensions = if is_map(actor.actor_extensions), do: actor.actor_extensions, else: %{}
    actor_uri = URI.parse(actor.ap_id || "")
    preferred_username = extensions["preferredUsername"] || nickname_localpart(actor.nickname)

    actor.is_active and not actor.local and actor.actor_type == "Service" and
      extensions["f3di:concreteType"] == "3DModel" and preferred_username == model_id and
      same_origin?(actor_uri, source_uri) and public_resource?(extensions)
  end

  defp public_resource?(data) do
    recipients =
      recipient_ids(data["to"]) ++ recipient_ids(data["cc"]) ++ recipient_ids(data["audience"])

    blind_recipients = recipient_ids(data["bto"]) ++ recipient_ids(data["bcc"])

    blind_recipients == [] and
      (recipients == [] or Pleroma.Constants.as_public() in recipients)
  end

  defp recipient_ids(value) when is_binary(value), do: [value]
  defp recipient_ids(value) when is_list(value), do: Enum.flat_map(value, &recipient_ids/1)
  defp recipient_ids(%{"id" => value}), do: recipient_ids(value)
  defp recipient_ids(%{"href" => value}), do: recipient_ids(value)
  defp recipient_ids(_value), do: []

  defp nickname_localpart(value) when is_binary(value) do
    value |> String.split("@", parts: 2) |> List.first()
  end

  defp nickname_localpart(_value), do: nil

  defp fetch_page(url) do
    headers = [{"accept", "text/html, application/xhtml+xml;q=0.9"}]

    options = [
      pool: :federation,
      public_only: true,
      redirect_middleware: nil,
      adapter: [
        follow_redirect: false,
        force_redirect: false,
        recv_timeout: @request_timeout,
        max_body: @maximum_body_bytes
      ]
    ]

    case HTTP.get(url, headers, options) do
      {:ok, %Tesla.Env{status: 200, body: body, headers: response_headers}}
      when is_binary(body) and byte_size(body) <= @maximum_body_bytes ->
        if html_content_type?(response_headers) do
          {:ok, body}
        else
          Logger.debug("Manyfold model preview returned a non-HTML media type",
            content_type: response_content_type(response_headers)
          )

          {:error, :unavailable}
        end

      response ->
        Logger.debug("Manyfold model preview page fetch was unavailable",
          response: preview_response_shape(response)
        )

        {:error, :unavailable}
    end
  end

  defp preview_response_shape({:ok, %Tesla.Env{status: status, body: body}}),
    do: {:http, status, body_shape(body)}

  defp preview_response_shape({:error, reason}), do: {:error, reason}
  defp preview_response_shape(_response), do: :unexpected

  defp body_shape(body) when is_binary(body), do: {:binary, byte_size(body)}
  defp body_shape(body) when is_list(body), do: :list
  defp body_shape(_body), do: :other

  defp html_content_type?(headers) do
    case response_content_type(headers) do
      nil -> true
      value -> value in ["text/html", "application/xhtml+xml"]
    end
  end

  defp response_content_type(headers) do
    Enum.find_value(headers, fn
      {name, value} when is_binary(name) and is_binary(value) ->
        if String.downcase(name) == "content-type" do
          value
          |> String.split(";", parts: 2)
          |> List.first()
          |> String.trim()
          |> String.downcase()
        end

      _header ->
        nil
    end)
  end

  defp find_preview(document, source_uri, model_id) do
    cards = document |> Floki.find(".preview-card") |> Enum.take(@maximum_cards)

    case Enum.find_value(cards, &preview_from_card(&1, source_uri, model_id)) do
      preview when is_map(preview) ->
        preview

      nil ->
        Logger.debug("Manyfold model page did not expose a supported public preview",
          cards: length(cards),
          code_elements: document |> Floki.find("code") |> length(),
          model_file_links: count_model_file_links(document, source_uri, model_id)
        )

        nil
    end
  end

  defp count_model_file_links(document, source_uri, model_id) do
    document
    |> Floki.attribute("a", "href")
    |> Enum.count(fn href ->
      case URI.merge(source_uri, href) do
        %URI{} = uri -> same_origin?(uri, source_uri) and model_file_path?(uri.path, model_id)
        _uri -> false
      end
    end)
  rescue
    _error -> 0
  end

  defp preview_from_card(card, source_uri, model_id) do
    with file_name when is_binary(file_name) <- card_file_name(card),
         format when format in ["stl", "obj", "ply"] <- file_format(file_name),
         href when is_binary(href) <- model_file_href(card, source_uri, model_id),
         %URI{} = file_uri <- URI.merge(source_uri, href),
         true <- same_origin?(file_uri, source_uri),
         true <- model_file_path?(file_uri.path, model_id),
         content_uri <- %{
           file_uri
           | path: file_uri.path <> "." <> format,
             query: nil,
             fragment: nil
         } do
      %{file_name: file_name, format: format, url: URI.to_string(content_uri)}
    else
      _error -> nil
    end
  end

  defp card_file_name(card) do
    card
    |> Floki.find("code")
    |> List.first()
    |> case do
      nil ->
        nil

      filename_element ->
        filename_element
        |> Floki.text()
        |> String.trim()
        |> case do
          value when value != "" and byte_size(value) <= 255 -> value
          _value -> nil
        end
    end
  end

  defp file_format(file_name) do
    case file_name |> Path.extname() |> String.downcase() do
      ".stl" -> "stl"
      ".obj" -> "obj"
      ".ply" -> "ply"
      _extension -> nil
    end
  end

  defp model_file_href(card, source_uri, model_id) do
    card
    |> Floki.attribute("a", "href")
    |> Enum.find(fn href ->
      case URI.merge(source_uri, href) do
        %URI{} = uri -> same_origin?(uri, source_uri) and model_file_path?(uri.path, model_id)
        _uri -> false
      end
    end)
  rescue
    _error -> nil
  end

  defp model_file_path?(path, model_id) when is_binary(path) do
    Regex.match?(~r{\A/models/#{Regex.escape(model_id)}/model_files/[A-Za-z0-9_-]+\z}, path)
  end

  defp model_file_path?(_path, _model_id), do: false

  defp model_source(source_url) when is_binary(source_url) and byte_size(source_url) <= 2_048 do
    with %URI{scheme: scheme, host: host, path: path, userinfo: nil, query: nil, fragment: nil} =
           uri
         when is_binary(host) <- URI.parse(source_url),
         true <- scheme in ["http", "https"],
         [model_id] <- Regex.run(@model_path, path || "", capture: :all_but_first) do
      {:ok, uri, model_id}
    else
      _error -> {:error, :not_found}
    end
  end

  defp model_source(_source_url), do: {:error, :not_found}

  defp same_origin?(left, right) do
    is_nil(left.userinfo) and is_nil(right.userinfo) and
      left.scheme == right.scheme and
      String.downcase(left.host || "") == String.downcase(right.host || "") and
      effective_port(left) == effective_port(right)
  end

  defp effective_port(%URI{port: port}) when is_integer(port), do: port
  defp effective_port(%URI{scheme: "http"}), do: 80
  defp effective_port(%URI{scheme: "https"}), do: 443
  defp effective_port(_uri), do: nil
end

# end of manyfold_model_preview.ex
