# Project: Unfathomably ActivityPub
#
# File: json_ld_context.ex
#
# Purpose:
#
#   Provide the portable JSON-LD context emitted with ActivityPub documents.
#
# Responsibilities:
#
#   * Load the maintained LitePub term definitions at compile time.
#   * Embed those definitions in outbound documents so remote parsers do not
#     need to fetch an instance-specific context URL.
#
# This file intentionally does NOT contain:
#
#   * ActivityPub object construction.
#   * HTTP routing for the legacy LitePub schema resource.

defmodule Pleroma.Web.ActivityPub.JSONLDContext do
  @moduledoc """
  Builds the JSON-LD context shared by outbound ActivityPub documents.

  The LitePub vocabulary remains available from the historical static schema
  URL, but embedding it avoids an extra network request and allows strict
  JSON-LD loaders to process actors hosted on private or otherwise restricted
  networks.
  """

  @schema_path Path.expand("../../../../priv/static/schemas/litepub-0.1.jsonld", __DIR__)
  @external_resource @schema_path

  @outbound_context @schema_path
                    |> File.read!()
                    |> Jason.decode!()
                    |> Map.fetch!("@context")

  @spec outbound() :: list()
  def outbound, do: @outbound_context
end

# end of json_ld_context.ex
