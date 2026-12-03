# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Unfathomably BE: formatter.ex
# Purpose: Render emoji without crossing plaintext or HTML attribute boundaries.
# Responsibilities: Emoji replacement, attribute escaping and plaintext rendering.
# Does not authorize media origins or replace the configured HTML scrubber.

defmodule Pleroma.Emoji.Formatter do
  alias Phoenix.HTML, as: PhoenixHTML

  alias Pleroma.Emoji
  alias Pleroma.HTML
  alias Pleroma.Web.MediaProxy

  # Display names are plaintext, unlike already-sanitized post bodies. Escape
  # before inserting trusted emoji markup, including the nil-emoji fast path.
  def emojify_text(nil, _emoji), do: ""

  def emojify_text(text, emoji) when is_binary(text) do
    text
    |> PhoenixHTML.html_escape()
    |> PhoenixHTML.safe_to_string()
    |> do_emojify(emoji, false, :plaintext)
  end

  def emojify(text) do
    emojify(text, Emoji.get_all())
  end

  def emojify(text, nil), do: text

  def emojify(text, emoji, strip \\ false) do
    do_emojify(text, emoji, strip, :html)
  end

  defp do_emojify(text, nil, _strip, _mode), do: text

  defp do_emojify(text, emoji, strip, mode) do
    # safe_* cache fields already contain HTML escaping. Attribute generation
    # needs the original values, otherwise URLs and labels are escaped twice.
    Enum.reduce(emoji, text, fn
      {_, %Emoji{code: code, file: file}}, rendered ->
        replace_emoji(rendered, code, file, strip, mode)

      {code, file}, rendered ->
        replace_emoji(rendered, code, file, strip, mode)

      _entry, rendered ->
        rendered
    end)
    |> HTML.filter_tags()
  end

  defp replace_emoji(text, code, file, strip, mode)
       when is_binary(code) and is_binary(file) do
    # Invalid metadata must not reach URL processing or create partial markup.
    if code != "" and file != "" and String.valid?(code) and String.valid?(file) do
      escaped_code =
        code
        |> PhoenixHTML.html_escape()
        |> PhoenixHTML.safe_to_string()

      # Rich HTML may already encode its shortcode. Plaintext names were
      # escaped here, so only the escaped spelling belongs to that boundary.
      patterns =
        case mode do
          :plaintext -> [":#{escaped_code}:"]
          :html -> Enum.uniq([":#{code}:", ":#{escaped_code}:"])
        end

      String.replace(text, patterns, prepare_emoji_html(code, file, strip))
    else
      text
    end
  end

  defp replace_emoji(text, _code, _file, _strip, _mode), do: text

  defp prepare_emoji_html(_emoji, _file, true), do: ""

  defp prepare_emoji_html(emoji, file, _strip) do
    attributes =
      [class: "emoji", alt: emoji, title: emoji, src: MediaProxy.url(file)]
      |> PhoenixHTML.attributes_escape()
      |> PhoenixHTML.safe_to_string()

    "<img#{attributes} />"
  end

  def demojify(text) do
    emojify(text, Emoji.get_all(), true)
  end

  def demojify(text, nil), do: text

  @doc "Outputs a list of the emoji-Maps in a text"
  def get_emoji_map(text) when is_binary(text) do
    Emoji.get_all()
    |> Enum.filter(fn {emoji, %Emoji{}} -> String.contains?(text, ":#{emoji}:") end)
    |> Enum.reduce(%{}, fn {name, %Emoji{file: file}}, acc ->
      Map.put(acc, name, Emoji.local_url(file))
    end)
  end

  def get_emoji_map(_), do: %{}
end

# end of formatter.ex
