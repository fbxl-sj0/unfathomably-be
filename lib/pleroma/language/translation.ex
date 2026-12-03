# Unfathomably: translation.ex
# Purpose: Translate and cache sanitized text through the configured provider.
# Responsibilities: Input shapes, provider authority, and translation/language caches.
# This file does not contain HTTP authorization or provider-specific network requests.

# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Language.Translation do
  @cachex Pleroma.Config.get([:cachex, :provider], Cachex)

  def configured? do
    provider = get_provider()

    !!provider and provider.configured?()
  end

  def missing_dependencies do
    case get_provider() do
      nil -> []
      provider -> provider.missing_dependencies()
    end
  end

  def translate(text, source_language, target_language)
      when is_binary(text) and (is_nil(source_language) or is_binary(source_language)) and
             is_binary(target_language) and byte_size(target_language) > 0 do
    provider = get_provider()

    # Configuration is authoritative even when an older result remains cached.
    # Capture the provider once so one request cannot mix two provider settings.
    if provider && provider.configured?() do
      translate_cached(provider, text, source_language, target_language)
    else
      {:error, :not_found}
    end
  end

  def translate(_text, _source_language, _target_language), do: {:error, :invalid_request}

  defp translate_cached(provider, text, source_language, target_language) do
    cache_key = get_cache_key(provider, text, source_language, target_language)

    case @cachex.get(:translations_cache, cache_key) do
      {:ok, nil} ->
        result = provider.translate(text, source_language, target_language) |> scrub_html()
        store_result(result, cache_key)
        result

      {:ok, result} ->
        {:ok, result}

      {:error, error} ->
        {:error, error}
    end
  end

  # OpenTranslate accepts "auto" for source detection, but discovers its
  # source list over HTTP. Instance metadata is requested on page load and
  # must not wait for that optional service.
  def instance_source_languages do
    case get_provider() do
      Pleroma.Language.Translation.Opentranslate -> {:ok, nil}
      _ -> supported_languages(:source)
    end
  end

  def supported_languages(type) when type in [:source, :target] do
    provider = get_provider()

    # Cached capabilities are not permission to use a disabled provider. Module
    # identity also keeps providers with the same display name independent.
    if provider && provider.configured?() do
      cache_key = {:translation_languages, provider, type}

      case @cachex.get(:translations_cache, cache_key) do
        {:ok, nil} ->
          result = provider.supported_languages(type)

          store_result(result, cache_key)

          result

        {:ok, result} ->
          {:ok, result}

        {:error, error} ->
          {:error, error}
      end
    else
      {:error, :not_found}
    end
  end

  def languages_matrix do
    provider = get_provider()

    if provider && provider.configured?() do
      cache_key = {:translation_languages_matrix, provider}

      case @cachex.get(:translations_cache, cache_key) do
        {:ok, nil} ->
          result = provider.languages_matrix()

          store_result(result, cache_key)

          result

        {:ok, result} ->
          {:ok, result}

        {:error, error} ->
          {:error, error}
      end
    else
      {:error, :not_found}
    end
  end

  defp get_provider, do: Pleroma.Config.get([__MODULE__, :provider])

  defp get_cache_key(provider, text, source_language, target_language) do
    # Tuple boundaries preserve nil and empty sources and prevent delimiter aliases.
    {:translation, provider, source_language, target_language, content_hash(text)}
  end

  defp store_result({:ok, result}, cache_key) do
    @cachex.put(:translations_cache, cache_key, result)
  end

  defp store_result(_, _), do: nil

  defp content_hash(text), do: :crypto.hash(:sha256, text) |> Base.encode64()

  defp scrub_html({:ok, %{content: content} = result}) when is_binary(content) do
    scrubbers = Pleroma.Config.get([:markup, :scrub_policy])
    content = Pleroma.HTML.filter_tags(content, scrubbers)

    {:ok, %{result | content: content}}
  end

  defp scrub_html(result), do: result
end

# end of translation.ex
