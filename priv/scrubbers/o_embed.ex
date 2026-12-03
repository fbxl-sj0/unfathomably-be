# Unfathomably o_embed.ex: Restrict legacy oEmbed scrubbing to iframe attributes.
# Provider trust and frame isolation belong to RichMedia.EmbedHTML, not labels.
defmodule Pleroma.HTML.Scrubber.OEmbed do
  @moduledoc """
  Scrubs OEmbed HTML
  """
  require FastSanitize.Sanitizer.Meta
  require Pleroma.HTML.URIAttributes
  alias FastSanitize.Sanitizer.Meta

  Meta.strip_comments()

  Meta.allow_tag_with_these_attributes(:iframe, [
    "width",
    "height",
    "allowfullscreen"
  ])

  Pleroma.HTML.URIAttributes.allow_tag_with_uri_attributes(:iframe, ["src"], ["http", "https"])

  Meta.strip_everything_not_covered()
end

# end of o_embed.ex
