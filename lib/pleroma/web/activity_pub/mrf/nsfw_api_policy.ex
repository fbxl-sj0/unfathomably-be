# Pleroma: A lightweight social networking server
# Copyright © 2017-2021 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably moderation
# File: nsfw_api_policy.ex
# Purpose: Classify attachments through the operator's configured image service.
# Responsibilities: Bound classifier responses and apply configured moderation.
# Does not fetch attachment URLs directly or relax federation address policy.
defmodule Pleroma.Web.ActivityPub.MRF.NsfwApiPolicy do
  @moduledoc """
  Hide, delete, or mark sensitive NSFW content with automated image classification.

  Requires a NSFW API server, configured like so:

      config :pleroma, :mrf_nsfw_api,
        url: "http://127.0.0.1:5000/",
        threshold: 0.7,
        mark_sensitive: true,
        unlist: false,
        reject: false

  The NSFW API server must implement an HTTP endpoint like this:

      curl http://localhost:5000/?url=https://fedi.com/images/001.jpg

  Returning a response like this:

      {"score": 0.314}

  Where a score is 0-1, with `1` being definitely NSFW.

  A good API server is here: https://github.com/EugenCepoi/nsfw_api
  You can run it with Docker with a one-liner:

      docker run -it -p 127.0.0.1:5000:5000/tcp --env PORT=5000 eugencepoi/nsfw_api:latest

  Options:

  - `url`: Base URL of the API server. Default: "http://127.0.0.1:5000/"
  - `threshold`: Lowest score to take action on. Default: `0.7`
  - `mark_sensitive`: Mark sensitive all detected NSFW content? Default: `true`
  - `unlist`: Unlist all detected NSFW content? Default: `false`
  - `reject`: Reject all detected NSFW content (takes precedence)? Default: `false`
  """
  alias Pleroma.Config
  alias Pleroma.Constants
  alias Pleroma.HTTP
  alias Pleroma.User

  require Logger
  require Pleroma.Constants

  @behaviour Pleroma.Web.ActivityPub.MRF.Policy
  @policy :mrf_nsfw_api

  def build_request_url(url) when is_binary(url) do
    with base when is_binary(base) <- Config.get([@policy, :url]),
         {:ok, %URI{scheme: scheme, host: host} = uri} <- URI.new(base),
         true <- scheme in ["http", "https"] and is_binary(host) and host != "" do
      query =
        (uri.query || "")
        |> URI.decode_query()
        |> Map.put("url", url)
        |> URI.encode_query()

      uri
      |> fix_path()
      |> Map.put(:query, query)
      |> Map.put(:fragment, nil)
      |> URI.to_string()
    else
      _ -> nil
    end
  end

  def build_request_url(_), do: nil

  def parse_url(url) do
    # Only the operator-configured classifier uses the trusted service pool.
    # User-supplied media remains an encoded parameter, never the destination.
    # Neither Tesla nor Hackney may redirect this exception to another host.
    options = [
      pool: :default,
      public_only: false,
      redirect_middleware: [],
      follow_redirect: false,
      force_redirect: false
    ]

    with request when is_binary(request) <- build_request_url(url),
         {:ok, %Tesla.Env{status: status, body: body}} when status in 200..299 <-
           HTTP.get(request, [], options),
         {:ok, data} <- decode_score(body) do
      {:ok, data}
    else
      nil -> api_failure(:invalid_api_url)
      {:ok, %Tesla.Env{status: status}} -> api_failure({:http_status, status})
      {:error, reason} -> api_failure(reason)
      _ -> api_failure(:invalid_api_response)
    end
  end

  defp decode_score(body) when is_binary(body) do
    case Jason.decode(body) do
      {:ok, %{"score" => score} = data} when is_number(score) and score >= 0 and score <= 1 ->
        {:ok, data}

      {:ok, _} ->
        {:error, :invalid_score}

      {:error, _} ->
        {:error, :invalid_json}
    end
  end

  defp decode_score(_), do: {:error, :invalid_response_body}

  defp api_failure(reason) do
    Logger.warning(
      "[NsfwApiPolicy]: The API server failed. Skipping. " <>
        inspect(reason, limit: 5, printable_limit: 100)
    )

    {:error, reason}
  end

  def check_url_nsfw(url) when is_binary(url) do
    threshold = classification_threshold()

    case parse_url(url) do
      {:ok, %{"score" => score}} when score >= threshold ->
        {:nsfw, %{url: url, score: score, threshold: threshold}}

      {:ok, %{"score" => score}} ->
        {:sfw, %{url: url, score: score, threshold: threshold}}

      _ ->
        {:sfw, %{url: url, score: nil, threshold: threshold}}
    end
  end

  def check_url_nsfw(%{"href" => url}) when is_binary(url) do
    check_url_nsfw(url)
  end

  def check_url_nsfw(url) do
    threshold = classification_threshold()
    {:sfw, %{url: url, score: nil, threshold: threshold}}
  end

  defp classification_threshold do
    case Config.get([@policy, :threshold]) do
      value when is_number(value) and value >= 0 and value <= 1 -> value
      _ -> 0.7
    end
  end

  def check_attachment_nsfw(%{"url" => urls} = attachment) when is_list(urls) do
    if Enum.all?(urls, &match?({:sfw, _}, check_url_nsfw(&1))) do
      {:sfw, attachment}
    else
      {:nsfw, attachment}
    end
  end

  def check_attachment_nsfw(%{"url" => url} = attachment) when is_binary(url) do
    case check_url_nsfw(url) do
      {:sfw, _} -> {:sfw, attachment}
      {:nsfw, _} -> {:nsfw, attachment}
    end
  end

  def check_attachment_nsfw(attachment), do: {:sfw, attachment}

  def check_object_nsfw(%{"attachment" => attachments} = object) when is_list(attachments) do
    if Enum.all?(attachments, &match?({:sfw, _}, check_attachment_nsfw(&1))) do
      {:sfw, object}
    else
      {:nsfw, object}
    end
  end

  def check_object_nsfw(%{"object" => %{} = object} = activity) do
    case check_object_nsfw(object) do
      {:sfw, _} -> {:sfw, activity}
      {:nsfw, _} -> {:nsfw, activity}
    end
  end

  def check_object_nsfw(object), do: {:sfw, object}

  @impl true
  def filter(activity) do
    with {:sfw, activity} <- check_object_nsfw(activity) do
      {:ok, activity}
    else
      {:nsfw, _data} -> handle_nsfw(activity)
    end
  end

  defp handle_nsfw(activity) do
    if Config.get([@policy, :reject]) do
      {:reject, activity}
    else
      {:ok,
       activity
       |> maybe_unlist()
       |> maybe_mark_sensitive()}
    end
  end

  defp maybe_unlist(activity) do
    if Config.get([@policy, :unlist]) do
      unlist(activity)
    else
      activity
    end
  end

  defp maybe_mark_sensitive(activity) do
    if Config.get([@policy, :mark_sensitive]) do
      mark_sensitive(activity)
    else
      activity
    end
  end

  def unlist(%{"to" => to, "cc" => cc, "actor" => actor} = activity) do
    with %User{} = user <- User.get_cached_by_ap_id(actor) do
      to =
        [user.follower_address | recipient_list(to)]
        |> List.delete(Constants.as_public())
        |> Enum.uniq()

      cc =
        [Constants.as_public() | recipient_list(cc)]
        |> List.delete(user.follower_address)
        |> Enum.uniq()

      activity
      |> Map.put("to", to)
      |> Map.put("cc", cc)
    else
      _ -> raise "[NsfwApiPolicy]: Could not find user #{actor}"
    end
  end

  def mark_sensitive(%{"object" => object} = activity) when is_map(object) do
    Map.put(activity, "object", mark_sensitive(object))
  end

  def mark_sensitive(activity) when is_map(activity) do
    tags = tag_list(activity["tag"]) ++ ["nsfw"]

    activity
    |> Map.put("tag", tags)
    |> Map.put("sensitive", true)
  end

  defp recipient_list(values) when is_list(values), do: Enum.flat_map(values, &recipient_list/1)
  defp recipient_list(value) when is_binary(value), do: [value]
  defp recipient_list(%{"id" => id}) when is_binary(id), do: [id]
  defp recipient_list(%{"href" => href}) when is_binary(href), do: [href]
  defp recipient_list(_), do: []

  defp tag_list(values) when is_list(values), do: Enum.filter(values, &valid_tag?/1)
  defp tag_list(value) when is_binary(value), do: [value]
  defp tag_list(value) when is_map(value), do: [value]
  defp tag_list(_), do: []

  defp valid_tag?(value) when is_binary(value), do: true
  defp valid_tag?(value) when is_map(value), do: true
  defp valid_tag?(_), do: false

  # Hackney needs a trailing slash
  defp fix_path(%URI{path: path} = uri) when is_binary(path) do
    path = String.trim_trailing(path, "/") <> "/"
    Map.put(uri, :path, path)
  end

  defp fix_path(%URI{path: nil} = uri), do: Map.put(uri, :path, "/")

  @impl true
  def describe do
    options = %{
      threshold: Config.get([@policy, :threshold]),
      mark_sensitive: Config.get([@policy, :mark_sensitive]),
      unlist: Config.get([@policy, :unlist]),
      reject: Config.get([@policy, :reject])
    }

    {:ok, %{@policy => options}}
  end

  @impl true
  def config_description do
    %{
      key: @policy,
      related_policy: to_string(__MODULE__),
      label: "NSFW API Policy",
      description:
        "Hide, delete, or mark sensitive NSFW content with automated image classification. Requires running an external API server.",
      children: [
        %{
          key: :url,
          type: :string,
          description: "Base URL of the API server.",
          suggestions: ["http://127.0.0.1:5000/"]
        },
        %{
          key: :threshold,
          type: :float,
          description: "Lowest score to take action on. Between 0 and 1.",
          suggestions: [0.7]
        },
        %{
          key: :mark_sensitive,
          type: :boolean,
          description: "Mark sensitive all detected NSFW content?",
          suggestions: [true]
        },
        %{
          key: :unlist,
          type: :boolean,
          description: "Unlist sensitive all detected NSFW content?",
          suggestions: [false]
        },
        %{
          key: :reject,
          type: :boolean,
          description: "Reject sensitive all detected NSFW content (takes precedence)?",
          suggestions: [false]
        }
      ]
    }
  end
end

# end of nsfw_api_policy.ex
