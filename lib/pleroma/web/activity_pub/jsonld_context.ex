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
  @display_end_time_uri "https://w3id.org/fep/8a8e/displayEndTime"
  @skos_broader_uri "http://www.w3.org/2004/02/skos/core#broader"
  @skos_in_scheme_uri "http://www.w3.org/2004/02/skos/core#inScheme"
  @skos_narrower_uri "http://www.w3.org/2004/02/skos/core#narrower"

  @outbound_terms %{
    "commentsPolicy" => "https://joinpeertube.org/ns#commentsPolicy",
    "broader" => %{
      "@id" => @skos_broader_uri,
      "@type" => "@id"
    },
    "displayEndTime" => @display_end_time_uri,
    "inScheme" => %{
      "@id" => @skos_in_scheme_uri,
      "@type" => "@id"
    },
    "narrower" => %{
      "@id" => @skos_narrower_uri,
      "@type" => "@id"
    }
  }

  @schema_context @schema_path
                  |> File.read!()
                  |> Jason.decode!()
                  |> Map.fetch!("@context")

  @outbound_context (case @schema_context do
                       %{} = context ->
                         Map.merge(context, @outbound_terms)

                       contexts when is_list(contexts) ->
                         case List.pop_at(contexts, -1) do
                           {%{} = inline_context, preceding_contexts} ->
                             preceding_contexts ++
                               [Map.merge(inline_context, @outbound_terms)]

                           _ ->
                             raise ArgumentError,
                                   "LitePub JSON-LD context list must end with an object"
                         end
                     end)

  @spec outbound() :: list()
  def outbound, do: @outbound_context
end

# end of json_ld_context.ex
