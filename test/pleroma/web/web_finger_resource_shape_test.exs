# Project: Unfathomably BE
# File: web_finger_resource_shape_test.exs
# Purpose: Reject structured WebFinger resources without raising parser errors.
# Responsibilities: Exercise JSON/XML routes and the supported internal API.
# This file does not fetch remote actors or define new portable account aliases.

defmodule Pleroma.Web.WebFingerResourceShapeTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.Web.WebFinger

  import Pleroma.Factory

  setup_all do: clear_config([:instance, :federating], true)

  test "local WebFinger handles Unicode nicknames and IDN domains" do
    clear_config([WebFinger, :domain], "café.example")
    insert(:user, nickname: "renée")

    expected_subject = "acct:ren%C3%A9e@xn--caf-dma.example"

    for resource <- [
          "acct:renée@café.example",
          "acct:renée@xn--caf-dma.example",
          "acct:ren%C3%A9e@xn--caf-dma.example"
        ] do
      assert {:ok, response} = WebFinger.webfinger(resource, "JSON")
      assert response["subject"] == expected_subject
    end
  end

  for {format, accept} <- [
        {"JSON", "application/jrd+json"},
        {"XML", "application/xrd+xml"}
      ] do
    @format format
    @accept accept

    test "#{format}: array resources return not found rather than a server error" do
      build_conn()
      |> put_req_header("accept", @accept)
      |> get("/.well-known/webfinger", %{"resource" => ["acct:unknown@localhost"]})
      |> response(404)
    end

    test "#{format}: map resources return not found rather than a server error" do
      build_conn()
      |> put_req_header("accept", @accept)
      |> get("/.well-known/webfinger", %{"resource" => %{"account" => "unknown"}})
      |> response(404)
    end

    test "#{format}: nonbinary internal resources have an ordinary error result" do
      for resource <- [nil, false, 1, [], %{}, ["acct:unknown@localhost"]] do
        assert {:error, "Couldn't find user"} = WebFinger.webfinger(resource, @format)
      end
    end
  end
end

# end of web_finger_resource_shape_test.exs
