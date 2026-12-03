# Project: Unfathomably BE WebFinger compatibility
# File: web_finger_remote_json_shape_test.exs
# Purpose: Protect remote JRD parsing against valid JSON with invalid shapes.
# Responsibilities: Exercise malformed 200 responses through remote resolution.
# This file does not contact public servers or change WebFinger response policy.

defmodule Pleroma.Web.WebFingerRemoteJsonShapeTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Web.WebFinger

  test "non-object JSON bodies are invalid WebFinger resources" do
    for body <- ["null", "[]", "0", "\"not-a-resource-descriptor\""] do
      domain = "webfinger-shape-#{System.unique_integer([:positive])}.example"

      Tesla.Mock.mock(fn %{url: url} ->
        case URI.parse(url).path do
          "/.well-known/host-meta" ->
            %Tesla.Env{status: 404, body: "", headers: []}

          "/.well-known/webfinger" ->
            %Tesla.Env{
              status: 200,
              body: body,
              headers: [{"content-type", "application/jrd+json"}]
            }
        end
      end)

      assert {:error, :invalid_webfinger} = WebFinger.finger("alice@" <> domain)
    end
  end
end

# end of web_finger_remote_json_shape_test.exs
