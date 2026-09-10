# Project: Unfathomably
# File: fetcher_content_negotiation_test.exs
# Purpose: Recover ActivityPub JSON from peers with narrow Accept negotiation.
# Responsibilities: Bounded retries, signing, and unchanged containment checks.
# This file does not contact peers or ingest production objects.

defmodule Pleroma.Object.FetcherContentNegotiationTest do
  use Pleroma.DataCase

  import Mock

  alias Pleroma.HTTP
  alias Pleroma.Object.Fetcher

  require Pleroma.Constants

  @moduletag capture_log: true
  @id "https://negotiation.example/objects/one"
  @html %Tesla.Env{
    status: 200,
    headers: [{"content-type", "text/html; charset=utf-8"}],
    body: "<html><body>Human presentation</body></html>"
  }

  setup do
    clear_config([:instance, :federating], true)
    clear_config([:activitypub, :sign_object_fetches], false)
    :ok
  end

  defp object do
    %{"id" => @id, "type" => "Note", "attributedTo" => "https://negotiation.example/users/alice"}
  end

  defp json_response(data, final_url \\ @id) do
    %Tesla.Env{
      status: 200,
      url: final_url,
      headers: [{"content-type", "application/activity+json"}],
      body: Jason.encode!(data)
    }
  end

  defp with_responses(responses, run) do
    # Each scripted exchange models a fresh peer response. Do not let a prior
    # 429 case's burst cooldown replace the next case's configured HTTP result.
    cache_key =
      {:remote_object_rate_limit, @id,
       Pleroma.Config.get([:activitypub, :sign_object_fetches], false)}

    Cachex.del(:object_cache, cache_key)
    {:ok, remaining} = Agent.start_link(fn -> responses end)

    with_mock HTTP, [:passthrough],
      get: fn @id, headers, opts ->
        next =
          Agent.get_and_update(remaining, fn
            [next | rest] -> {next, rest}
            [] -> {:unexpected_request, []}
          end)

        assert {accept, response} = next

        expected =
          if accept == :default, do: Pleroma.Constants.activity_json_accept_header(), else: accept

        assert List.keyfind(headers, "accept", 0) == {"accept", expected}
        assert opts[:public_only] == true
        assert opts[:pool] == :federation

        if Pleroma.Config.get([:activitypub, :sign_object_fetches]) do
          assert {"signature", signature} = List.keyfind(headers, "signature", 0)
          assert is_binary(signature)
          assert {"date", _} = List.keyfind(headers, "date", 0)
          assert {Pleroma.Tesla.Middleware.FederationRedirect, _} = opts[:redirect_middleware]
        end

        response
      end do
      result = run.()
      assert Agent.get(remaining, & &1) == []
      result
    end
  end

  defp fallback(data, final_url \\ @id) do
    [
      {:default, {:ok, @html}},
      {"application/activity+json", {:ok, json_response(data, final_url)}}
    ]
  end

  test "recovers an object without accepting the HTML as ActivityPub" do
    with_responses(fallback(object()), fn ->
      assert {:ok, data} = Fetcher.fetch_and_contain_remote_object_from_id(@id)
      assert data == object()
    end)
  end

  test "recovers collection metadata through the same bounded negotiation" do
    data = %{"id" => @id, "type" => "OrderedCollection", "orderedItems" => []}

    with_responses(fallback(data), fn ->
      assert {:ok, ^data} = Fetcher.fetch_and_contain_remote_collection_from_id(@id)
    end)
  end

  test "persistent HTML stops after exactly one retry" do
    with_responses([{:default, {:ok, @html}}, {"application/activity+json", {:ok, @html}}], fn ->
      assert {:error, {:content_type, "text/html; charset=utf-8"}} =
               Fetcher.fetch_and_contain_remote_object_from_id(@id)
    end)
  end

  test "a successful negotiated JSON response is not fetched twice" do
    with_responses([{:default, {:ok, json_response(object())}}], fn ->
      assert {:ok, _} = Fetcher.fetch_and_contain_remote_object_from_id(@id)
    end)
  end

  test "HTTP failures retain their existing outcomes without a negotiation retry" do
    for {code, reason} <- [
          {403, :forbidden},
          {404, :not_found},
          {410, :not_found},
          {429, {:http, 429}},
          {503, {:http, 503}}
        ] do
      with_responses([{:default, {:ok, %Tesla.Env{status: code}}}], fn ->
        assert {:error, ^reason} = Fetcher.fetch_and_contain_remote_object_from_id(@id)
      end)
    end
  end

  test "fallback does not permit an unrelated object identifier" do
    with_responses(
      fallback(Map.put(object(), "id", "https://negotiation.example/objects/other")),
      fn ->
        assert {:error, :object_identifier_mismatch} =
                 Fetcher.fetch_and_contain_remote_object_from_id(@id)
      end
    )
  end

  test "fallback preserves final-response origin containment" do
    with_responses(fallback(object(), "https://other.example/objects/one"), fn ->
      assert {:error, :final_response_origin_mismatch} =
               Fetcher.fetch_and_contain_remote_object_from_id(@id)
    end)
  end

  test "both attempts are signed and keep public-only redirect options" do
    clear_config([:activitypub, :sign_object_fetches], true)

    with_responses(fallback(object()), fn ->
      assert {:ok, _} = Fetcher.fetch_and_contain_remote_object_from_id(@id)
    end)
  end
end

# end of fetcher_content_negotiation_test.exs
