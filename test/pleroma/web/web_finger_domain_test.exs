# Pleroma: A lightweight social networking server
# Copyright © 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: web_finger_domain_test.exs
# Purpose: Preserve discovery authority and resource query boundaries.
# Does not contact real federation peers.

defmodule Pleroma.Web.WebFingerDomainTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Web.WebFinger

  test "rejects domain syntax that can change the WebFinger request target" do
    for account <- [
          "alice@example.com/path",
          "alice@example.com?query=value",
          "alice@example.com#fragment",
          "alice@user@example.com"
        ] do
      assert {:error, reason} = WebFinger.finger(account)
      assert reason in [:webfinger_invalid_domain, :webfinger_no_domain]
    end
  end

  test "uses an IDNA A-label in the WebFinger host and acct resource" do
    test_pid = self()
    ascii_host = "xn--bcher-kva.example"

    Tesla.Mock.mock(fn %{url: url} ->
      parsed_url = URI.parse(url)
      assert parsed_url.host == ascii_host

      if is_binary(parsed_url.query) and String.contains?(parsed_url.query, "resource=") do
        send(test_pid, {:webfinger_resource_url, url})
      end

      {:ok, %Tesla.Env{status: 404, body: ""}}
    end)

    _ = WebFinger.finger("alice@b\u00fccher.example")

    assert_receive {:webfinger_resource_url, resource_url}

    assert URI.parse(resource_url).query
           |> URI.decode_query()
           |> Map.fetch!("resource") == "acct:alice@#{ascii_host}"
  end

  test "rejects IDNA-invalid hosts before making a WebFinger request" do
    Tesla.Mock.mock(fn _request -> flunk("invalid IDN host reached the HTTP client") end)

    assert {:error, :webfinger_invalid_domain} = WebFinger.finger("alice@\u{1F4A9}.example")
  end

  test "an actor URL's path, query and fragment remain one resource value" do
    owner = self()
    resource = "https://resource.example/users/alice@local?view=full&resource=other#profile"

    Tesla.Mock.mock(fn %{url: url} ->
      uri = URI.parse(url)
      assert uri.host == "resource.example"

      if uri.path == "/.well-known/webfinger" do
        send(owner, {:resource_query, URI.decode_query(uri.query)})
      end

      {:ok, %Tesla.Env{status: 404, body: ""}}
    end)

    assert {:error, {:http_status, 404}} = WebFinger.finger(resource)
    assert_receive {:resource_query, %{"resource" => ^resource} = query}
    assert map_size(query) == 1
  end
end

# end of web_finger_domain_test.exs
