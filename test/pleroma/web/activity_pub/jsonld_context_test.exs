# Project: Unfathomably ActivityPub
# File: test/pleroma/web/activity_pub/jsonld_context_test.exs
# Purpose: Verify extensions preserve the configured outbound JSON-LD context.
# Responsibilities: Check standard context references and inline term additions.
# This file does not exercise remote JSON-LD loading or HTTP delivery.
defmodule Pleroma.Web.ActivityPub.JSONLDContextTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.ActivityPub.JSONLDContext

  test "adds displayEndTime to the inline context without flattening the list" do
    context = JSONLDContext.outbound()

    assert [
             "https://www.w3.org/ns/activitystreams",
             "https://w3id.org/security/v1",
             inline_context
           ] = context

    assert inline_context["Hashtag"] == "as:Hashtag"
    assert inline_context["displayEndTime"] == "https://w3id.org/fep/8a8e/displayEndTime"
  end

  test "maps SKOS narrower relations to IRIs" do
    inline_context = JSONLDContext.outbound() |> Enum.find(&is_map/1)

    assert inline_context["narrower"] == %{
             "@id" => "http://www.w3.org/2004/02/skos/core#narrower",
             "@type" => "@id"
           }
  end
end

# end of test/pleroma/web/activity_pub/jsonld_context_test.exs
