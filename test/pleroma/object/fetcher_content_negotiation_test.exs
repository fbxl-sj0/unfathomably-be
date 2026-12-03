# Project: Unfathomably
# File: fetcher_content_negotiation_test.exs
# Purpose: Recover ActivityPub JSON from peers with narrow Accept negotiation.
# Responsibilities: Bounded retries, signing, and unchanged containment checks.
# This file does not contact peers or ingest production objects.

defmodule Pleroma.Object.FetcherContentNegotiationTest do
  use Pleroma.DataCase

  import Mock

  alias Pleroma.HTTP
  alias Pleroma.HTTP.DocumentBudget
  alias Pleroma.HTTP.RemoteDocument
  alias Pleroma.Keys
  alias Pleroma.NativeDocumentPeer, as: Peer
  alias Pleroma.NativeSignatureFixture
  alias Pleroma.Object.Fetcher
  alias Pleroma.Web.ActivityPub.InternalFetchActor
  alias Pleroma.Web.ActivityPub.Relay

  require Pleroma.Constants

  @moduletag capture_log: true
  @id "https://negotiation.example/objects/one"
  @profiled_json Pleroma.Constants.activity_json_canonical_mime_type()
  @combined_accept Pleroma.Constants.activity_json_accept_header()
  @html %Tesla.Env{
    status: 200,
    headers: [{"content-type", "text/html; charset=utf-8"}],
    body: "<html><body>Human presentation</body></html>"
  }
  @signature_failure "Unauthorized: authentication NOT PASSED for public key"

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
      request: fn :get, @id, "", headers, opts ->
        next =
          Agent.get_and_update(remaining, fn
            [next | rest] -> {next, rest}
            [] -> {:unexpected_request, []}
          end)

        {accept, signer, response} =
          case next do
            {accept, response} -> {accept, nil, response}
            {accept, signer, response} -> {accept, signer, response}
          end

        assert List.keyfind(headers, "accept", 0) == {"accept", accept}
        assert opts[:public_only] == true
        assert opts[:pool] == :federation

        assert_signed_request(headers, opts, signer)
        record_response(response, opts[:document_budget])
      end do
      result = run.()
      assert Agent.get(remaining, & &1) == []
      result
    end
  end

  defp fallback(data, final_url \\ @id) do
    [
      {@profiled_json, {:ok, @html}},
      {@combined_accept, {:ok, @html}},
      {"application/activity+json", {:ok, json_response(data, final_url)}}
    ]
  end

  defp with_final_response(request_url, final_url, data, run) do
    with_mock HTTP, [:passthrough],
      request: fn :get, ^request_url, "", headers, opts ->
        assert opts[:public_only] == true
        assert opts[:pool] == :federation

        assert_signed_request(headers, opts)
        record_response({:ok, json_response(data, final_url)}, opts[:document_budget])
      end do
      run.()
    end
  end

  defp assert_signed_request(headers, opts, signer \\ nil) do
    if Pleroma.Config.get([:activitypub, :sign_object_fetches]) do
      assert {"signature", signature} = List.keyfind(headers, "signature", 0)
      assert is_binary(signature)
      assert {"date", _} = List.keyfind(headers, "date", 0)
      middlewares = opts[:redirect_middleware]
      assert is_list(middlewares)

      assert {Pleroma.Tesla.Middleware.FederationRedirect, redirect_opts} =
               List.keyfind(middlewares, Pleroma.Tesla.Middleware.FederationRedirect, 0)

      assert {Pleroma.Tesla.Middleware.DocumentBudget, budget_opts} =
               List.keyfind(middlewares, Pleroma.Tesla.Middleware.DocumentBudget, 0)

      assert budget_opts[:budget] == opts[:document_budget]

      if signer do
        assert String.contains?(signature, signer)

        {RemoteDocument, :resign, [{Fetcher, :resign_fetch_request, [actor]}, true]} =
          redirect_opts[:signer]

        assert actor.ap_id == signer
      end
    end
  end

  # The callback replaces the complete HTTP boundary. Model its physical
  # request and observed redirect, not just Tesla.Env's presentation metadata.
  # The real-wire cases below independently exercise production middleware.
  defp record_response({:ok, %Tesla.Env{} = response} = result, budget) do
    current = DocumentBudget.current_url(budget, @id)

    with :ok <- DocumentBudget.prepare_request(budget, current),
         :ok <- DocumentBudget.request(budget, current),
         :ok <- record_redirect(budget, current, response.url),
         :ok <- DocumentBudget.response(budget, response.body) do
      result
    end
  end

  defp record_response(result, _budget), do: result

  defp record_redirect(_budget, _current, final_url) when final_url in [nil, ""], do: :ok
  defp record_redirect(_budget, current, current), do: :ok

  defp record_redirect(budget, _current, final_url) do
    with :ok <- DocumentBudget.follow(budget, final_url) do
      DocumentBudget.request(budget, DocumentBudget.current_url(budget, final_url))
    end
  end

  test "accepts an exact HTTPS transport upgrade without changing a legacy actor ID" do
    request_url = "http://negotiation.example/actors/service"
    final_url = "https://negotiation.example/actors/service"

    data = %{
      "id" => request_url,
      "type" => "Application",
      "url" => request_url,
      "publicKey" => %{"id" => request_url <> "#main-key", "owner" => request_url}
    }

    with_final_response(request_url, final_url, data, fn ->
      assert {:ok, ^data} = Fetcher.fetch_and_contain_remote_object_from_id(request_url)
    end)
  end

  test "accepts an exact HTTPS upgrade for a legacy collection" do
    request_url = "http://negotiation.example/actors/service/followers"
    final_url = "https://negotiation.example/actors/service/followers"
    data = %{"id" => request_url, "type" => "OrderedCollection", "orderedItems" => []}

    with_final_response(request_url, final_url, data, fn ->
      assert {:ok, ^data} = Fetcher.fetch_and_contain_remote_collection_from_id(request_url)
    end)
  end

  test "HTTPS upgrades retain signed public-only request options" do
    clear_config([:activitypub, :sign_object_fetches], true)
    request_url = "http://negotiation.example/objects/signed"
    final_url = "https://negotiation.example/objects/signed"
    data = %{"id" => request_url, "type" => "Note"}

    with_final_response(request_url, final_url, data, fn ->
      assert {:ok, ^data} = Fetcher.fetch_and_contain_remote_object_from_id(request_url)
    end)
  end

  test "a transport upgrade cannot authorize a different object origin" do
    request_url = "http://negotiation.example/objects/one"
    final_url = "https://negotiation.example/objects/one"
    data = %{"id" => "http://victim.example/objects/one", "type" => "Note", "url" => request_url}

    with_final_response(request_url, final_url, data, fn ->
      assert {:error, :object_origin_mismatch} =
               Fetcher.fetch_and_contain_remote_object_from_id(request_url)
    end)
  end

  test "HTTPS downgrades still fail final-response origin containment" do
    with_final_response(@id, "http://negotiation.example/objects/one", object(), fn ->
      assert {:error, :final_response_origin_mismatch} =
               Fetcher.fetch_and_contain_remote_object_from_id(@id)
    end)
  end

  test "HTTP upgrades do not combine host aliases or changes with a scheme change" do
    request_url = "http://negotiation.example/objects/one"
    data = %{"id" => request_url, "type" => "Note"}

    for host <- ["www.negotiation.example", "other.example"] do
      with_final_response(request_url, "https://#{host}/objects/one", data, fn ->
        assert {:error, :final_response_origin_mismatch} =
                 Fetcher.fetch_and_contain_remote_object_from_id(request_url)
      end)
    end
  end

  test "HTTP upgrades do not authorize custom-port changes" do
    for {request_url, final_url} <- [
          {"http://negotiation.example:8080/objects/one",
           "https://negotiation.example/objects/one"},
          {"http://negotiation.example/objects/one",
           "https://negotiation.example:8443/objects/one"}
        ] do
      data = %{"id" => request_url, "type" => "Note"}

      with_final_response(request_url, final_url, data, fn ->
        assert {:error, :final_response_origin_mismatch} =
                 Fetcher.fetch_and_contain_remote_object_from_id(request_url)
      end)
    end
  end

  test "HTTP upgrades do not authorize path or query changes" do
    request_url = "http://negotiation.example/objects/one"
    data = %{"id" => request_url, "type" => "Note"}

    for final_url <- [
          "https://negotiation.example/objects/other",
          "https://negotiation.example/objects/one?changed=1"
        ] do
      with_final_response(request_url, final_url, data, fn ->
        assert {:error, :final_response_origin_mismatch} =
                 Fetcher.fetch_and_contain_remote_object_from_id(request_url)
      end)
    end
  end

  test "HTTP upgrades do not accept credential-bearing final URLs" do
    request_url = "http://negotiation.example/objects/one"
    data = %{"id" => request_url, "type" => "Note"}
    final_url = "https://user:password@negotiation.example/objects/one"

    with_final_response(request_url, final_url, data, fn ->
      # The transport budget refuses credential-bearing targets before a
      # response can reach object-origin containment.
      assert {:error, :invalid_address} =
               Fetcher.fetch_and_contain_remote_object_from_id(request_url)
    end)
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

  test "persistent HTML stops after the three available representations" do
    with_responses(
      [
        {@profiled_json, {:ok, @html}},
        {@combined_accept, {:ok, @html}},
        {"application/activity+json", {:ok, @html}}
      ],
      fn ->
        assert {:error, {:content_type, "text/html; charset=utf-8"}} =
                 Fetcher.fetch_and_contain_remote_object_from_id(@id)
      end
    )
  end

  test "a successful negotiated JSON response is not fetched twice" do
    with_responses([{@profiled_json, {:ok, json_response(object())}}], fn ->
      assert {:ok, _} = Fetcher.fetch_and_contain_remote_object_from_id(@id)
    end)
  end

  test "406 falls back to the broader media ranges used by legacy peers" do
    data = object()
    response = %{json_response(data) | headers: [{"content-type", "application/json"}]}

    with_responses(
      [
        {@profiled_json, {:ok, %Tesla.Env{status: 406}}},
        {@combined_accept, {:ok, response}}
      ],
      fn -> assert {:ok, ^data} = Fetcher.fetch_and_contain_remote_object_from_id(@id) end
    )
  end

  test "a peer that refuses every representation returns a 406" do
    refusal = {:ok, %Tesla.Env{status: 406}}

    with_responses(
      [
        {@profiled_json, refusal},
        {@combined_accept, refusal},
        {"application/activity+json", refusal}
      ],
      fn ->
        assert {:error, {:http, 406}} = Fetcher.fetch_and_contain_remote_object_from_id(@id)
      end
    )
  end

  test "HTTP failures retain their existing outcomes without a negotiation retry" do
    for {code, reason} <- [
          {400, {:http, 400}},
          {401, :forbidden},
          {403, :forbidden},
          {404, :not_found},
          {410, :not_found},
          {429, {:http, 429}},
          {503, {:http, 503}}
        ] do
      with_responses([{@profiled_json, {:ok, %Tesla.Env{status: code}}}], fn ->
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

  test "accepts an apex host redirect to its www alias" do
    final_url = "https://www.negotiation.example/objects/one"

    with_responses([{@profiled_json, {:ok, json_response(object(), final_url)}}], fn ->
      assert {:ok, _} = Fetcher.fetch_and_contain_remote_object_from_id(@id)
    end)
  end

  test "each representation request is signed and keeps public-only redirect options" do
    clear_config([:activitypub, :sign_object_fetches], true)

    with_responses(fallback(object()), fn ->
      assert {:ok, _} = Fetcher.fetch_and_contain_remote_object_from_id(@id)
    end)
  end

  test "a signed public fetch retries a 401 once with the relay actor" do
    clear_config([:activitypub, :sign_object_fetches], true)

    with_responses(
      [
        {@profiled_json, InternalFetchActor.get_actor().ap_id,
         {:ok, %Tesla.Env{status: 401, body: @signature_failure}}},
        {@profiled_json, Relay.ap_id(), {:ok, json_response(object())}}
      ],
      fn ->
        assert {:ok, data} = Fetcher.fetch_and_contain_remote_object_from_id(@id)
        assert data == object()
      end
    )
  end

  test "a signed 403 never retries under a different actor" do
    clear_config([:activitypub, :sign_object_fetches], true)

    with_responses(
      [{@profiled_json, InternalFetchActor.get_actor().ap_id, {:ok, %Tesla.Env{status: 403}}}],
      fn ->
        assert {:error, :forbidden} = Fetcher.fetch_and_contain_remote_object_from_id(@id)
      end
    )
  end

  test "a generic signed 401 never retries under a different actor" do
    clear_config([:activitypub, :sign_object_fetches], true)

    with_responses(
      [{@profiled_json, InternalFetchActor.get_actor().ap_id, {:ok, %Tesla.Env{status: 401}}}],
      fn ->
        assert {:error, :forbidden} = Fetcher.fetch_and_contain_remote_object_from_id(@id)
      end
    )
  end

  test "a second 401 stops after the single relay retry" do
    clear_config([:activitypub, :sign_object_fetches], true)

    with_responses(
      [
        {@profiled_json, InternalFetchActor.get_actor().ap_id,
         {:ok, %Tesla.Env{status: 401, body: @signature_failure}}},
        {@profiled_json, Relay.ap_id(), {:ok, %Tesla.Env{status: 401, body: @signature_failure}}}
      ],
      fn ->
        assert {:error, :forbidden} = Fetcher.fetch_and_contain_remote_object_from_id(@id)
      end
    )
  end

  test "a migrated permalink resolves the canonical object, not an old-origin forgery" do
    canonical_id = "https://new-blog.example/?p=42"

    data = %{
      "id" => canonical_id,
      "type" => "Note",
      "url" => @id,
      "attributedTo" => "https://new-blog.example/?author=0"
    }

    canonical = %Pleroma.Object{data: data}

    with_mock Pleroma.Object, [:passthrough],
      get_cached_by_ap_id: fn
        @id -> nil
        ^canonical_id -> canonical
      end do
      with_responses(
        [{@profiled_json, {:ok, json_response(data, "https://new-blog.example/post")}}],
        fn ->
          assert {:ok, ^canonical} = Fetcher.fetch_object_from_id(@id)
        end
      )
    end
  end

  test "cross-origin data is not accepted without an actual redirect" do
    data = Map.merge(object(), %{"id" => "https://victim.example/post", "url" => @id})

    with_responses([{@profiled_json, {:ok, json_response(data)}}], fn ->
      assert {:error, :object_origin_mismatch} =
               Fetcher.fetch_and_contain_remote_object_from_id(@id)
    end)
  end

  test "a redirect cannot vouch for an object owned by a third origin" do
    data = Map.merge(object(), %{"id" => "https://victim.example/post", "url" => @id})

    with_responses(
      [{@profiled_json, {:ok, json_response(data, "https://redirect.example/post")}}],
      fn ->
        assert {:error, :final_response_origin_mismatch} =
                 Fetcher.fetch_and_contain_remote_object_from_id(@id)
      end
    )
  end

  test "an already redirected fetch does not follow another canonical hint" do
    data = Map.merge(object(), %{"id" => "https://new-blog.example/post", "url" => @id})

    with_mock Pleroma.Object, [:passthrough], get_cached_by_ap_id: fn _id -> nil end do
      with_responses([{@profiled_json, {:ok, json_response(data, data["id"])}}], fn ->
        assert {:error, :object_origin_mismatch} =
                 Fetcher.fetch_object_from_id(@id, canonical_redirect_resolved: true)
      end)
    end
  end

  test "a peer rejecting an Accept list receives the single profiled media type first" do
    {peer, responses} = wire_peer()
    url = Peer.scoped_url(peer, "/object")
    data = %{"id" => url, "type" => "Note"}

    response = fn request ->
      case List.keyfind(request.headers, "accept", 0) do
        {"accept", @profiled_json} ->
          Peer.json(data)

        _ ->
          %{
            status: 400,
            headers: [{"content-type", "application/problem+json"}],
            body: ~s({"title":"Bad Request","status":400})
          }
      end
    end

    Agent.update(responses, &Map.put(&1, URI.parse(url).path, response))
    assert {:ok, ^data} = Fetcher.fetch_and_contain_remote_object_from_id(url)
    assert length(Peer.requests(peer)) == 1
  end

  test "the real HTTP wire resolves a same-origin canonical redirect" do
    {peer, responses} = wire_peer()
    requested = Peer.scoped_url(peer, "/permalink")
    canonical = Peer.scoped_url(peer, "/object")

    data = %{
      "id" => canonical,
      "type" => "Note",
      "attributedTo" => Peer.scoped_url(peer, "/actor")
    }

    Agent.update(responses, fn _ ->
      %{
        URI.parse(requested).path => Peer.redirect(canonical),
        URI.parse(canonical).path => Peer.json(data)
      }
    end)

    assert {:ok, ^data} = Fetcher.fetch_and_contain_remote_object_from_id(requested)

    assert Enum.map(Peer.requests(peer), & &1.target) ==
             [URI.parse(requested).path, URI.parse(canonical).path]
  end

  test "the real HTTP wire rejects a redirected old-origin impersonation" do
    {origin, responses} = wire_peer()
    requested = Peer.scoped_url(origin, "/object")

    forged = %{
      "id" => requested,
      "type" => "Note",
      "attributedTo" => Peer.scoped_url(origin, "/actor")
    }

    attacker = Peer.start(fn _request -> Peer.json(forged) end)
    redirected = Peer.scoped_url(attacker, "/forgery")

    Agent.update(responses, fn _ ->
      %{URI.parse(requested).path => Peer.redirect(redirected)}
    end)

    assert {:error, :final_response_origin_mismatch} =
             Fetcher.fetch_and_contain_remote_object_from_id(requested)

    assert length(Peer.requests(origin)) == 1
    assert length(Peer.requests(attacker)) == 1
  end

  test "real wire signatures bind query strings, empty queries and custom ports" do
    {peer, responses} = wire_peer()
    clear_config([:activitypub, :sign_object_fetches], true)
    signer = InternalFetchActor.get_actor()
    {:ok, _private_key, public_key} = Keys.keys_from_pem(signer.keys)

    for query <- ["?x=1", "?"] do
      url = Peer.scoped_url(peer, "/signed") <> query
      uri = URI.parse(url)
      target = uri.path <> query
      data = %{"id" => url, "type" => "Note"}
      Agent.update(responses, &Map.put(&1, target, Peer.json(data)))
      assert {:ok, ^data} = Fetcher.fetch_and_contain_remote_object_from_id(url)
      request = List.last(Peer.requests(peer))
      assert request.target == target
      {"signature", signature} = List.keyfind(request.headers, "signature", 0)
      assert String.contains?(signature, signer.ap_id)
      assert [_, components] = Regex.run(~r/headers="([^"]+)"/, signature)
      assert [_, encoded] = Regex.run(~r/signature="([^"]+)"/, signature)
      signed_headers = String.split(components)
      assert "(request-target)" in signed_headers
      assert "host" in signed_headers
      assert "date" in signed_headers

      # Gun normally emits Host itself. This independent fixture adapter does
      # not, so derive the expected authority from the logical request rather
      # than trusting a value supplied in the signature parameters.
      headers =
        request.headers
        |> Map.new()
        |> Map.put("host", "8.8.8.8:#{peer.port}")
        |> Map.put("(request-target)", "get " <> target)

      signing_string = HTTPSignatures.build_signing_string(headers, signed_headers)
      assert :public_key.verify(signing_string, :sha256, Base.decode64!(encoded), public_key)
    end

    assert length(Peer.requests(peer)) == 2
  end

  defp wire_peer do
    # Only the owned public-literal adapter connects to loopback. Address
    # admission remains production-strength; this is not DNS or TLS proof.
    clear_config(:env, :prod)
    clear_config([:http, :private_address_allowlist], [])
    Mox.set_mox_global()
    NativeSignatureFixture.start()
    previous_adapter = Application.get_env(:tesla, :adapter)
    Application.put_env(:tesla, :adapter, Peer.Adapter)
    on_exit(fn -> Application.put_env(:tesla, :adapter, previous_adapter) end)
    responses = start_supervised!({Agent, fn -> %{} end})

    peer =
      Peer.start(fn %{target: target} = request ->
        case Agent.get(responses, &Map.fetch!(&1, target)) do
          respond when is_function(respond, 1) -> respond.(request)
          response -> response
        end
      end)

    {peer, responses}
  end
end

# end of fetcher_content_negotiation_test.exs
