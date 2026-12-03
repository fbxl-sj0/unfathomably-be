# Project: Unfathomably ActivityPub federation
# File: discourse_group_actor_compat.ex
# Purpose: Adapt local Group actor attribution for Discourse's scalar-only importer.
# Responsibilities: Detect Discourse ActivityPub requests and adjust only the
#   known moderator-collection plus owner attribution form.
# Does not contain: General ActivityPub rendering or Threadiverse moderation logic.

defmodule Pleroma.Web.Plugs.ActivityPub.DiscourseGroupActorCompat do
  @moduledoc false
  @behaviour Plug

  import Plug.Conn

  @discourse_user_agent "discourse-activitypub/"
  @activitystreams_profile "https://www.w3.org/ns/activitystreams"
  @moderators_collection "/collections/moderators"

  @impl Plug
  def init(options), do: options

  @impl Plug
  def call(conn, _options) do
    scalar_attribution_request? = scalar_attribution_request?(conn)

    register_before_send(conn, fn response ->
      adapt_group_actor(response, scalar_attribution_request?)
    end)
  end

  defp scalar_attribution_request?(conn) do
    discourse_user_agent?(conn) or activitystreams_jsonld_request?(conn)
  end

  defp discourse_user_agent?(conn) do
    Enum.any?(get_req_header(conn, "user-agent"), fn value ->
      String.starts_with?(String.downcase(value), @discourse_user_agent)
    end)
  end

  defp activitystreams_jsonld_request?(conn) do
    Enum.any?(get_req_header(conn, "accept"), &activitystreams_jsonld_accept?/1)
  end

  defp activitystreams_jsonld_accept?(value) do
    value
    |> String.split(",")
    |> Enum.any?(fn media_range ->
      case String.split(media_range, ";") do
        [media_type | parameters] ->
          String.downcase(String.trim(media_type)) == "application/ld+json" and
            activitystreams_profile?(parameters)

        _ ->
          false
      end
    end)
  end

  defp activitystreams_profile?(parameters) do
    Enum.any?(parameters, fn parameter ->
      case String.split(parameter, "=", parts: 2) do
        [name, value] ->
          profile = value |> String.trim() |> String.trim("\"") |> String.downcase()

          String.downcase(String.trim(name)) == "profile" and
            profile == @activitystreams_profile

        _ ->
          false
      end
    end)
  end

  defp adapt_group_actor(conn, discourse_request?) do
    with 200 <- conn.status,
         true <- activitypub_json_response?(conn),
         {:ok, %{"type" => "Group", "attributedTo" => values} = actor} <-
           Jason.decode(conn.resp_body),
         {:ok, owner} <- scalar_group_owner(values) do
      conn = vary_by_request_headers(conn)

      if discourse_request? do
        body = Jason.encode!(Map.put(actor, "attributedTo", owner))

        %{conn | resp_body: body}
        |> delete_resp_header("content-length")
      else
        conn
      end
    else
      _ -> conn
    end
  end

  defp activitypub_json_response?(conn) do
    Enum.any?(get_resp_header(conn, "content-type"), fn value ->
      content_type = String.downcase(value)

      String.starts_with?(content_type, "application/activity+json") or
        String.starts_with?(content_type, "application/ld+json")
    end)
  end

  # The Discourse importer resolves attributedTo as one actor. It crashes on
  # arrays, so only collapse our exact [moderators collection, owner] shape.
  # Threadiverse clients continue receiving the standards-compatible array.
  defp scalar_group_owner(values) when is_list(values) do
    moderator_collections = Enum.filter(values, &moderators_collection?/1)
    remaining = Enum.reject(values, &moderators_collection?/1)

    case {moderator_collections, remaining} do
      {[_moderators], [owner]} when is_binary(owner) ->
        if collection_uri?(owner), do: :error, else: {:ok, owner}

      {[_moderators], [%{"id" => owner_id} = owner]} when is_binary(owner_id) ->
        if collection_uri?(owner_id), do: :error, else: {:ok, owner}

      _ ->
        :error
    end
  end

  defp scalar_group_owner(_values), do: :error

  defp moderators_collection?(value) when is_binary(value),
    do: String.contains?(value, @moderators_collection)

  defp moderators_collection?(%{"id" => id}) when is_binary(id),
    do: moderators_collection?(id)

  defp moderators_collection?(_value), do: false

  defp collection_uri?(value), do: String.contains?(value, "/collections/")

  defp vary_by_request_headers(conn) do
    values =
      conn
      |> get_resp_header("vary")
      |> Enum.flat_map(&String.split(&1, ","))
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))

    cond do
      Enum.any?(values, &(&1 == "*")) ->
        conn

      true ->
        vary_headers =
          Enum.reduce(["Accept", "User-Agent"], values, fn header, acc ->
            if Enum.any?(acc, &(String.downcase(&1) == String.downcase(header))) do
              acc
            else
              acc ++ [header]
            end
          end)

        put_resp_header(conn, "vary", Enum.join(vary_headers, ", "))
    end
  end
end

# end of discourse_group_actor_compat.ex
