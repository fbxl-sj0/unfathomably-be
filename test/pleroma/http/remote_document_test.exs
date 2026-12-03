# Project: Unfathomably remote communications tests
# File: remote_document_test.exs
# Purpose: Qualify policy shared by Worlds requests and ordinary federation.
# Responsibilities: Exercise real HTTP wire, deadlines, redirects and peer admission.
# Does not contact public peers, change production state or claim TLS qualification.
defmodule Pleroma.HTTP.RemoteDocumentTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.HTTP
  alias Pleroma.HTTP.DocumentBudget
  alias Pleroma.HTTP.RemoteCooldown
  alias Pleroma.HTTP.RemoteDocument
  alias Pleroma.NativeDocumentPeer, as: Peer

  import Mock

  setup do
    clear_config(:env, :prod)
    clear_config([:http, :private_address_allowlist], [])
    previous_adapter = Application.get_env(:tesla, :adapter)
    Application.put_env(:tesla, :adapter, Peer.Adapter)
    key = {RemoteCooldown, :origins}
    previous_state = :persistent_term.get(key, :missing)
    :persistent_term.erase(key)

    on_exit(fn ->
      Application.put_env(:tesla, :adapter, previous_adapter)

      if previous_state == :missing,
        do: :persistent_term.erase(key),
        else: :persistent_term.put(key, previous_state)
    end)

    :ok
  end

  test "credential-bearing document URLs are rejected before HTTP" do
    peer = Peer.start(fn _ -> Peer.json(%{"unexpected" => true}) end)
    uri = URI.parse(Peer.url(peer, "/credentialed"))
    url = %{uri | userinfo: "user:pass"} |> URI.to_string()

    assert {:error, :invalid_address} = RemoteDocument.get(url)
    assert Peer.requests(peer) == []
  end

  test "redirects to credential-bearing URLs are rejected before the next request" do
    peer =
      Peer.start(fn
        %{target: "/start"} ->
          Peer.redirect("http://user:pass@127.0.0.1/credentialed")
      end)

    assert {:error, :invalid_address} = RemoteDocument.get(Peer.url(peer, "/start"))
    assert length(Peer.requests(peer)) == 1
  end

  test "public provider JSON follows bounded unsigned redirects" do
    peer =
      Peer.start(fn
        %{target: "/search"} -> Peer.redirect("/results")
        %{target: "/results"} -> Peer.json(%{"items" => []})
      end)

    assert {:ok, %{"items" => []}} = RemoteDocument.get_json(Peer.url(peer, "/search"))
    assert Enum.map(Peer.requests(peer), & &1.target) == ["/search", "/results"]
  end

  test "an ActivityPub document fetch refuses an initially defederated host" do
    peer = Peer.start(fn _ -> Peer.json(%{"unexpected" => true}) end)

    with_mock Pleroma.FederationStatus, [:passthrough],
      for_host: fn "8.8.8.8" -> %{defederated: true} end do
      assert {:error, :forbidden} =
               RemoteDocument.get(Peer.url(peer, "/actor"), [], federation_policy: true)

      assert Peer.requests(peer) == []
    end
  end

  test "an ActivityPub redirect cannot reach a defederated destination" do
    {:ok, redirect_target} = Agent.start_link(fn -> nil end)

    peer =
      Peer.start(fn
        %{target: "/start"} -> Peer.redirect(Agent.get(redirect_target, & &1))
        _ -> Peer.json(%{"unexpected" => true})
      end)

    destination =
      Peer.url(peer, "/blocked")
      |> String.replace("8.8.8.8", "8.8.4.4")

    Agent.update(redirect_target, fn _ -> destination end)

    with_mock Pleroma.FederationStatus, [:passthrough],
      for_host: fn
        "8.8.8.8" -> %{defederated: false}
        "8.8.4.4" -> %{defederated: true}
      end do
      assert {:error, :forbidden} =
               RemoteDocument.get(Peer.url(peer, "/start"), [], federation_policy: true)

      assert Enum.map(Peer.requests(peer), & &1.target) == ["/start"]
    end
  end

  test "a Worlds refusal pauses another federation path on the same peer" do
    peer =
      Peer.start(fn _ ->
        Map.merge(Peer.json(%{}), %{status: 429, headers: [{"retry-after", "120"}]})
      end)

    assert {:ok, %{status: 429}} = RemoteDocument.get(Peer.url(peer, "/search"))
    assert {:ok, %{status: 429}} = HTTP.get(Peer.url(peer, "/actor"))
    assert length(Peer.requests(peer)) == 1
  end

  test "an ActivityPub refusal pauses public provider searches" do
    peer =
      Peer.start(fn _ ->
        Map.merge(Peer.json(%{}), %{status: 429, headers: [{"retry-after", "120"}]})
      end)

    assert {:ok, %{status: 429}} = HTTP.get(Peer.url(peer, "/actor"))
    assert {:error, :provider_unavailable} = RemoteDocument.get_json(Peer.url(peer, "/search"))
    assert length(Peer.requests(peer)) == 1
  end

  test "POST redirects do not replay a body at another endpoint" do
    peer = Peer.start(fn _ -> Map.put(Peer.redirect("/elsewhere"), :status, 307) end)
    assert {:ok, %{status: 307}} = RemoteDocument.post(Peer.url(peer, "/query"), "{}")
    assert length(Peer.requests(peer)) == 1
  end

  test "anonymous resource policy can refuse redirects explicitly" do
    peer = Peer.start(fn _ -> Peer.redirect("/elsewhere") end)

    assert {:ok, %{status: 302}} =
             RemoteDocument.get(Peer.url(peer, "/resource"), [], redirects: false)

    assert length(Peer.requests(peer)) == 1
  end

  test "provider response limits apply before JSON decoding" do
    peer = Peer.start(fn _ -> Peer.json(%{"name" => String.duplicate("x", 100)}) end)

    assert {:error, :document_body_limit} =
             RemoteDocument.get(Peer.url(peer, "/large"), [], adapter: [max_body: 32])
  end

  test "redirect loops terminate under the same document owner" do
    peer = Peer.start(fn _ -> Peer.redirect("/loop") end)
    assert {:error, :document_resolution_loop} = RemoteDocument.get(Peer.url(peer, "/loop"))
    assert length(Peer.requests(peer)) == 1
  end

  test "a provider read has one total deadline and retires its socket owner" do
    peer = Peer.start(fn _ -> %{wait_for_client_close: true} end)
    assert {:error, :timeout} = RemoteDocument.get(Peer.url(peer, "/slow"), [], recv_timeout: 50)
    # Socket ownership ends with the lookup worker. The peer's separate Agent
    # can observe that close slightly later on a loaded QA guest.
    assert_socket_closed(peer, 20)
  end

  test "an existing AP token keeps its request allowance across provider calls" do
    peer = Peer.start(fn _ -> Peer.json(%{}) end)
    url = Peer.url(peer, "/object")

    assert {:error, :document_request_limit} =
             DocumentBudget.run(
               fn budget ->
                 :ok = DocumentBudget.start(budget, url)
                 assert {:ok, _} = RemoteDocument.get(url, [], document_budget: budget)
                 RemoteDocument.get(url, [], document_budget: budget)
               end,
               max_requests: 1
             )

    assert length(Peer.requests(peer)) == 1
  end

  defp assert_socket_closed(peer, attempts) do
    cond do
      Peer.closed(peer) == 1 ->
        :ok

      attempts > 0 ->
        Process.sleep(10)
        assert_socket_closed(peer, attempts - 1)

      true ->
        flunk("Timed-out request left its fixture socket open")
    end
  end
end

# end of remote_document_test.exs
