# Pleroma: A lightweight social networking server
# Copyright (C) 2026 Unfathomably Authors
# SPDX-License-Identifier: AGPL-3.0-only
# File: inbox_request_context.ex
# Purpose: Preserve parser-proved body digest context across signature retries.
# Responsibilities: Compact trusted metadata and consistent worker restoration.
# Does not store body copies, verify signatures or authorize activity effects.

defmodule Pleroma.Web.ActivityPub.InboxRequestContext do
  @fields [
    {:digest, :inbox_digest},
    {:content_digest, :inbox_content_digest},
    {:content_digest_valid, :inbox_content_digest_valid}
  ]
  @job_keys ~w(inbox_digest inbox_content_digest inbox_content_digest_valid)

  def request_context(%Plug.Conn{assigns: assigns}) do
    Enum.reduce(@fields, %{}, fn {assign_key, context_key}, context ->
      case Map.fetch(assigns, assign_key) do
        {:ok, value} -> Map.put(context, context_key, value)
        :error -> context
      end
    end)
  end

  def job_context(request) do
    request
    |> Map.take(Enum.map(@fields, &elem(&1, 1)))
    |> Map.new(fn {key, value} -> {Atom.to_string(key), value} end)
  end

  def restore(
        %{
          "inbox_digest" => digest,
          "inbox_content_digest" => content_digest,
          "inbox_content_digest_valid" => valid?
        },
        headers
      )
      when is_binary(digest) and is_binary(content_digest) and is_boolean(valid?) and
             is_list(headers) do
    with {:ok, hash} <- legacy_digest_hash(digest),
         true <- content_digest == "sha-256=:#{hash}:",
         true <- header_values(headers, "digest") in [[], [digest]],
         true <- valid? == (header_values(headers, "content-digest") == [content_digest]) do
      {:ok, %{digest: digest, content_digest: content_digest, content_digest_valid: valid?}}
    else
      _ -> {:error, :invalid_inbox_digest_context}
    end
  end

  def restore(args, headers) when is_map(args) do
    if Enum.any?(@job_keys, &Map.has_key?(args, &1)) do
      {:error, :invalid_inbox_digest_context}
    else
      historical_context(headers)
    end
  end

  def restore(_args, _headers), do: {:error, :invalid_inbox_digest_context}

  # Before explicit context fields existed, HTTPSignaturePlug replaced Digest
  # with the parser's computed value before queueing headers. That server-side
  # projection can restore historical Content-Digest evidence and, critically,
  # reject a claimed modern digest belonging to different bytes. Without that
  # computed projection, retain only the old verifier's own requirements.
  defp historical_context(headers) when is_list(headers) do
    case {header_values(headers, "digest"), header_values(headers, "content-digest")} do
      {[digest], [content_digest]} ->
        with {:ok, hash} <- legacy_digest_hash(digest) do
          {:ok, %{content_digest_valid: content_digest == "sha-256=:#{hash}:"}}
        end

      _ ->
        {:ok, %{}}
    end
  end

  defp historical_context(_headers), do: {:error, :invalid_inbox_digest_context}

  # A SHA-256 digest is 32 bytes (44 Base64 characters). The generous bounded
  # textual limit accommodates its algorithm/padding without decoding arbitrary
  # large or malformed queue values. No request body is retained a second time.
  defp legacy_digest_hash(digest) when byte_size(digest) <= 128 do
    with [hash] <- Regex.run(~r/\Asha-256=([A-Za-z0-9+\/=]+)\z/i, digest, capture: :all_but_first),
         {:ok, bytes} <- Base.decode64(hash),
         true <- byte_size(bytes) == 32 do
      {:ok, hash}
    else
      _ -> {:error, :invalid_inbox_digest_context}
    end
  end

  defp legacy_digest_hash(_digest), do: {:error, :invalid_inbox_digest_context}

  defp header_values(headers, name) do
    for {key, value} <- headers, String.downcase(key) == name, do: value
  end
end

# end of inbox_request_context.ex
