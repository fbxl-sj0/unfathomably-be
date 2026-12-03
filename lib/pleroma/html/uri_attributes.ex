# Project: Unfathomably BE
# File: uri_attributes.ex
# Purpose: Validate URL-valued HTML attributes using browser-compatible scheme parsing.
# Responsibilities: Generate scrubber callbacks and reject hidden or malformed schemes.
# This file intentionally does not sanitize markup or rewrite URLs.

# Pleroma: A lightweight social networking server
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.HTML.URIAttributes do
  @moduledoc """
  URI attribute rules for HTML scrubbers.

  Browsers remove tabs and newlines anywhere in a URL and leading control
  characters before interpreting its scheme. URI.parse/1 does not perform that
  normalization, so a value such as `java\tscript:` can otherwise pass a
  scheme-less URL check and execute as JavaScript in the browser.
  """

  defmacro allow_tag_with_uri_attributes(tag, attrs, valid_schemes) do
    for attr <- attrs do
      quote do
        def scrub_attribute(unquote(tag), {unquote(attr), "&" <> _}), do: nil

        def scrub_attribute(unquote(tag), {unquote(attr), uri} = attribute) do
          if Pleroma.HTML.URIAttributes.valid_scheme?(uri, unquote(valid_schemes)),
            do: attribute
        end
      end
    end
  end

  @spec valid_scheme?(term(), term()) :: boolean()
  def valid_scheme?(uri, valid_schemes) when is_binary(uri) and is_list(valid_schemes) do
    if String.valid?(uri) do
      scheme =
        uri
        |> String.replace(~r/[\t\n\r]/, "")
        |> String.replace(~r/\A[\x00-\x20]+/, "")
        |> URI.parse()
        |> Map.get(:scheme)

      is_nil(scheme) or scheme in valid_schemes
    else
      false
    end
  end

  def valid_scheme?(_uri, _valid_schemes), do: false
end

# end of uri_attributes.ex
