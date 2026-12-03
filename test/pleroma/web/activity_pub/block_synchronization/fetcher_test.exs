# Project: Unfathomably block synchronization qualification
# File: fetcher_test.exs
# Purpose: Exercise signed collection fetches and conservative pagination.
# Responsibilities: Actual signature bytes, collection metadata and bounded work.
# This file does not contact production peers or mutate block relationships.
defmodule Pleroma.Web.ActivityPub.BlockSynchronization.FetcherTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.HTTP.MessageSignatures
  alias Pleroma.HTTP.RemoteDocument
  alias Pleroma.HTTP.SignatureNegotiation
  alias Pleroma.Keys
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Fetcher
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Policy
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Protocol
  alias Pleroma.Web.Endpoint

  import Mock
  import Pleroma.Factory

  @peer "https://fetch-block.example"
  @url @peer <> "/blocks?recipient=local"
  @zero String.duplicate("0", 64)
  @diagnostic "Unauthorized: authentication NOT PASSED for public key"

  setup do
    clear_config([:instance, :federating], true)
    clear_config([:mrf_simple, :reject], [])
    clear_config([:mrf_simple, :accept], [])
    clear_config([:instance, :quarantined_instances], [])
    clear_config([:activitypub, :sign_query_part], true)

    clear_config(Policy,
      enabled: true,
      receive: true,
      disclose: false,
      managed_origin: Endpoint.url(),
      peer_allowlist: [@peer]
    )

    SignatureNegotiation.forget(@url)
    on_exit(fn -> SignatureNegotiation.forget(@url) end)
    actor = build(:user)
    {:ok, _private, public} = Keys.keys_from_pem(actor.keys)
    %{actor: actor, public: public}
  end

  defp item(name \\ "alice"),
    do: %{
      "type" => "Block",
      "actor" => @peer <> "/users/" <> name,
      "object" => Endpoint.url() <> "/users/bob"
    }

  defp root(items \\ []) do
    {:ok, digest} = Protocol.digest(Enum.map(items, &{&1["actor"], &1["object"]}))

    %{
      "id" => @url,
      "type" => "OrderedCollection",
      "totalItems" => length(items),
      "orderedItems" => items,
      "blockSynchronizationDigest" => digest
    }
  end

  defp page(items, extra \\ %{}),
    do:
      Map.merge(
        %{"type" => "OrderedCollectionPage", "partOf" => @url, "orderedItems" => items},
        extra
      )

  defp response(document), do: {:ok, %Tesla.Env{status: 200, body: Jason.encode!(document)}}

  defp run(context, documents, options \\ []) do
    counter = start_supervised!({Agent, fn -> [] end}, id: make_ref())

    with_mock RemoteDocument, [:passthrough],
      get: fn url, headers, request_options ->
        headers = Enum.map(headers, fn {name, value} -> {String.downcase(name), value} end)
        assert request_options[:public_only] == true
        assert request_options[:redirects] == false
        assert request_options[:document_budget]

        try do
          assert_signature(url, headers, context.public)
        rescue
          exception ->
            Agent.update(
              counter,
              &(&1 ++ [%{error: Exception.format(:error, exception, __STACKTRACE__)}])
            )

            reraise exception, __STACKTRACE__
        end

        number =
          Agent.get_and_update(counter, fn requests ->
            {length(requests) + 1, requests ++ [%{url: url, headers: headers}]}
          end)

        case Map.fetch!(documents, url) do
          fun when is_function(fun, 1) -> fun.(number)
          value -> value
        end
      end do
      result = Fetcher.fetch(@url, @peer, Keyword.put_new(options, :signer, context.actor))
      requests = Agent.get(counter, & &1)
      errors = for %{error: error} <- requests, do: error
      assert errors == [], Enum.join(errors, "\n")
      {result, requests}
    end
  end

  # Reconstruct the Cavage base independently rather than calling the signer
  # to check its own output. RFC 9421 uses the real request verifier.
  defp assert_signature(url, headers, public) do
    fields = Map.new(headers)

    if Map.has_key?(fields, "signature-input") do
      # An incoming Plug connection deliberately uses the local endpoint's
      # scheme. Verify this outgoing peer request against its actual TLS URL,
      # not the private test server's HTTP endpoint.
      request = %{method: "GET", target_uri: url, req_headers: headers}
      assert MessageSignatures.validate_result(request, public) == :ok

      assert MessageSignatures.validate_result(
               %{request | target_uri: url <> "&tampered=1"},
               public
             ) ==
               {:error, :invalid_signature}
    else
      [_, signature] = Regex.run(~r/signature="([^"]+)"/, fields["signature"])
      [_, covered] = Regex.run(~r/headers="([^"]+)"/, fields["signature"])
      uri = URI.parse(url)
      target = (uri.path || "/") <> if(uri.query, do: "?" <> uri.query, else: "")
      values = Map.put(fields, "(request-target)", "get " <> target)

      base =
        covered
        |> String.split(" ")
        |> Enum.map_join("\n", &(&1 <> ": " <> Map.fetch!(values, &1)))

      assert :public_key.verify(base, :sha256, Base.decode64!(signature), public)
    end
  end

  test "complete collection uses its own digest and preserves exact pairs", context do
    {result, requests} = run(context, %{@url => response(root([item()]))})
    assert {:ok, snapshot} = result
    assert Protocol.removals_allowed?(snapshot, true)
    assert snapshot.pairs == [{item()["actor"], item()["object"]}]
    assert length(requests) == 1
  end

  test "complete empty collection is different from a refusal", context do
    {result, _} = run(context, %{@url => response(root())})
    assert {:ok, snapshot} = result
    assert Protocol.removals_allowed?(snapshot, true)
    assert snapshot.pairs == []
  end

  test "relative first and next pages share one complete snapshot", context do
    collection =
      root([item(), item("carol")]) |> Map.put("orderedItems", []) |> Map.put("first", "/pages/1")

    documents = %{
      @url => response(collection),
      (@peer <> "/pages/1") => response(page([item()], %{"next" => "2"})),
      (@peer <> "/pages/2") => response(page([item("carol")]))
    }

    {result, requests} = run(context, documents)
    assert {:ok, snapshot} = result
    assert Protocol.removals_allowed?(snapshot, true)
    assert length(snapshot.pairs) == 2
    assert length(requests) == 3
  end

  test "typed page descriptors are fetched rather than treated as empty pages", context do
    collection =
      root([item()])
      |> Map.put("orderedItems", [])
      |> Map.put("first", %{"type" => "OrderedCollectionPage", "id" => "/page"})

    {result, requests} =
      run(context, %{@url => response(collection), (@peer <> "/page") => response(page([item()]))})

    assert {:ok, snapshot} = result
    assert Protocol.removals_allowed?(snapshot, true)
    assert length(requests) == 2
  end

  test "inline pages need no second request", context do
    collection = root([item()]) |> Map.put("orderedItems", []) |> Map.put("first", page([item()]))
    {result, requests} = run(context, %{@url => response(collection)})
    assert {:ok, snapshot} = result
    assert Protocol.removals_allowed?(snapshot, true)
    assert length(requests) == 1
  end

  test "expanded digest and collection type names are accepted", context do
    collection =
      root()
      |> Map.delete("blockSynchronizationDigest")
      |> Map.put("https://w3id.org/fep/070c#blockSynchronizationDigest", @zero)
      |> Map.put("type", "https://www.w3.org/ns/activitystreams#OrderedCollection")

    {result, _} = run(context, %{@url => response(collection)})
    assert {:ok, snapshot} = result
    assert Protocol.removals_allowed?(snapshot, true)
  end

  test "root digest cannot be inferred from items or a hint", context do
    {result, _} =
      run(context, %{@url => response(Map.delete(root(), "blockSynchronizationDigest"))})

    assert {:error, _} = result
  end

  test "wrong own digest cannot authorize removals", context do
    {result, _} =
      run(context, %{
        @url => response(Map.put(root([item()]), "blockSynchronizationDigest", @zero))
      })

    assert {:ok, snapshot} = result
    refute Protocol.removals_allowed?(snapshot, true)
  end

  test "duplicate items cannot appear to be a complete set", context do
    collection =
      root([item()]) |> Map.put("orderedItems", [item(), item()]) |> Map.put("totalItems", 2)

    {result, _} = run(context, %{@url => response(collection)})
    assert {:ok, snapshot} = result
    refute Protocol.removals_allowed?(snapshot, true)
  end

  test "conflicting item aliases fail instead of selecting one", context do
    {result, _} = run(context, %{@url => response(Map.put(root(), "items", [item()]))})
    assert {:error, :ambiguous_items} = result
  end

  test "malformed first-page map is not silently omitted", context do
    {result, _} = run(context, %{@url => response(Map.put(root(), "first", %{}))})
    assert {:error, :invalid_page_reference} = result
  end

  test "foreign next origin is rejected without making another request", context do
    {result, requests} =
      run(context, %{@url => response(Map.put(root(), "next", "https://foreign.example/page"))})

    assert {:error, :unsafe_reference} = result
    assert length(requests) == 1
  end

  test "a later failed page preserves additions but forbids removals", context do
    collection = Map.put(root([item()]), "next", "/page")

    {result, _} =
      run(context, %{@url => response(collection), (@peer <> "/page") => {:error, :timeout}})

    assert {:ok, snapshot} = result
    assert length(snapshot.pairs) == 1
    refute Protocol.removals_allowed?(snapshot, true)
    assert snapshot.fetch_error == :temporary_fetch_failure
  end

  test "changed page digest invalidates the collection", context do
    collection = Map.put(root(), "first", "/page")
    changed = page([], %{"blockSynchronizationDigest" => String.duplicate("a", 64)})

    {result, _} =
      run(context, %{@url => response(collection), (@peer <> "/page") => response(changed)})

    assert {:ok, snapshot} = result
    refute Protocol.removals_allowed?(snapshot, true)
    assert snapshot.fetch_error == :inconsistent_page
  end

  test "a page from another parent cannot complete this collection", context do
    collection = Map.put(root(), "first", "/page")

    {result, _} =
      run(context, %{
        @url => response(collection),
        (@peer <> "/page") => response(page([], %{"partOf" => @peer <> "/other"}))
      })

    assert {:ok, snapshot} = result
    refute Protocol.removals_allowed?(snapshot, true)
  end

  test "next-page cycles are incomplete and bounded", context do
    {result, requests} = run(context, %{@url => response(Map.put(root(), "next", @url))})
    assert {:ok, snapshot} = result
    refute Protocol.removals_allowed?(snapshot, true)
    assert snapshot.fetch_error == :page_loop
    assert length(requests) == 1
  end

  test "page budget stops before the next request", context do
    {result, requests} =
      run(context, %{@url => response(Map.put(root(), "next", "/page"))}, max_pages: 1)

    assert {:ok, snapshot} = result
    refute Protocol.removals_allowed?(snapshot, true)
    assert snapshot.fetch_error == :page_limit
    assert length(requests) == 1
  end

  test "body and item budgets never bless truncated snapshots", context do
    {result, _} = run(context, %{@url => response(root())}, max_bytes: 10)
    assert {:error, :body_limit} = result

    clear_config(Policy,
      enabled: true,
      receive: true,
      managed_origin: Endpoint.url(),
      peer_allowlist: [@peer],
      max_items: 1
    )

    {result, _} = run(context, %{@url => response(root([item(), item("carol")]))})
    assert {:ok, snapshot} = result
    refute Protocol.removals_allowed?(snapshot, true)
    assert length(snapshot.pairs) == 1
  end

  test "206 is partial even when its body looks complete", context do
    {result, _} =
      run(context, %{@url => {:ok, %Tesla.Env{status: 206, body: Jason.encode!(root())}}})

    assert {:ok, snapshot} = result
    refute Protocol.removals_allowed?(snapshot, true)
  end

  test "generic unauthorized and forbidden never retry", context do
    for status <- [401, 403] do
      {result, requests} =
        run(context, %{@url => {:ok, %Tesla.Env{status: status, body: "Unauthorized"}}})

      assert {:error, :peer_refused} = result
      assert length(requests) == 1
    end
  end

  test "confirmed authentication failure retries one signed format only", context do
    {result, requests} =
      run(context, %{
        @url => fn
          1 -> {:ok, %Tesla.Env{status: 401, body: @diagnostic}}
          2 -> response(root())
        end
      })

    assert {:ok, snapshot} = result
    assert Protocol.removals_allowed?(snapshot, true)
    assert length(requests) == 2
    refute List.keymember?(hd(requests).headers, "signature-input", 0)
    assert List.keymember?(List.last(requests).headers, "signature-input", 0)
  end

  test "redirects and temporary refusals are not empty snapshots", context do
    for {status, reason} <- [
          {302, :unexpected_status},
          {429, :temporary_fetch_failure},
          {503, :temporary_fetch_failure}
        ] do
      {result, requests} = run(context, %{@url => {:ok, %Tesla.Env{status: status, body: ""}}})
      assert {:error, ^reason} = result
      assert length(requests) == 1
    end
  end

  test "disabled receiving and invalid signers make no requests", context do
    {result, requests} = run(context, %{}, signer: %{context.actor | is_active: false})
    assert {:error, :invalid_signer} = result
    assert requests == []
    clear_config(Policy, [])
    {result, requests} = run(context, %{})
    assert {:error, :invalid_or_disabled_fetch} = result
    assert requests == []
  end

  test "invalid budgets fail before network work", context do
    for options <- [[max_pages: 0], [max_pages: 21], [timeout: 30_001], [max_bytes: 16_777_217]] do
      {result, requests} = run(context, %{}, options)
      assert {:error, :invalid_fetch_limits} = result
      assert requests == []
    end
  end
end

# end of fetcher_test.exs
