# Unfathomably BE - activitypub_document_test.exs
# Purpose: Qualify document discovery through real HTTP wire and native fetchers.
# Responsibilities: Alternates, shared limits, signing retries and identity safety.
# Does not contact public peers, post activities or prove real TLS handshakes.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.HTTP.ActivityPubDocumentTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.HTTP
  alias Pleroma.HTTP.ActivityPubDocument, as: Document
  alias Pleroma.NativeDNSFixture, as: DNSFixture
  alias Pleroma.NativeDocumentPeer, as: Peer
  alias Pleroma.NativeSignatureFixture
  alias Pleroma.Object.Fetcher
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Workers.RemoteFetcherWorker

  import ExUnit.CaptureLog

  setup do
    clear_config(:env, :prod)
    clear_config([:instance, :federating], true)
    clear_config([:http, :private_address_allowlist], [])
    clear_config([:activitypub, :sign_object_fetches], false)
    Mox.set_mox_global()
    NativeSignatureFixture.start()
    previous_adapter = Application.get_env(:tesla, :adapter)
    Application.put_env(:tesla, :adapter, Peer.Adapter)
    on_exit(fn -> Application.put_env(:tesla, :adapter, previous_adapter) end)
    :ok
  end

  test "actor reads count a fresh absent host once across different paths" do
    dns = DNSFixture.start()
    first = "https://#{dns.host}/first"
    second = "https://#{dns.host}/second"

    assert capture_log([level: :warning], fn ->
             assert {:error, :unresolvable_address} = ActivityPub.make_user_from_ap_id(first)
           end) =~ "Could not read user"

    assert capture_log([level: :warning], fn ->
             assert {:error, :unresolvable_address} = ActivityPub.make_user_from_ap_id(second)
           end) == ""

    assert length(DNSFixture.requests(dns)) == 2

    assert Pleroma.Repo.get_by!(Pleroma.Instances.Instance, host: dns.host).metadata.failure_count ==
             1

    assert Cachex.get(:actor_dns_failure_cache, second) == {:ok, nil}
  end

  test "redirected actor failures count against the actual absent host" do
    dns = DNSFixture.start()
    missing = "http://#{dns.host}/actor"

    peer = Peer.start(fn _request -> Peer.redirect(missing) end)
    first = Peer.scoped_url(peer, "/first")
    second = Peer.scoped_url(peer, "/second")
    original = Pleroma.Repo.get_by(Pleroma.Instances.Instance, host: "8.8.8.8")

    assert capture_log([level: :warning], fn ->
             assert {:error, :unresolvable_address} = ActivityPub.make_user_from_ap_id(first)
           end) =~ "Could not read user"

    assert capture_log([level: :warning], fn ->
             assert {:error, :unresolvable_address} = ActivityPub.make_user_from_ap_id(second)
           end) == ""

    assert length(Peer.requests(peer)) == 2
    assert length(DNSFixture.requests(dns)) == 2

    assert Pleroma.Repo.get_by!(Pleroma.Instances.Instance, host: dns.host).metadata.failure_count ==
             1

    assert Pleroma.Repo.get_by(Pleroma.Instances.Instance, host: "8.8.8.8") == original
  end

  test "JSON returns the actual requested document and wire URL" do
    peer = Peer.start(fn _ -> Peer.json(%{"type" => "Note"}) end)
    assert {:ok, body, url} = load(peer, "/json")
    assert Jason.decode!(body)["type"] == "Note"
    assert url == Peer.url(peer, "/json")
    assert length(Peer.requests(peer)) == 1
  end

  test "HTTP Link handles a quoted comma and a relative ActivityPub target" do
    peer =
      Peer.start(fn
        %{target: "/page"} ->
          Peer.html("", [
            {"link",
             "</ignored>; rel=other; title=\"a,b\", </object>; rel=alternate; type=\"application/activity+json\""}
          ])

        %{target: "/object"} ->
          Peer.json(%{"type" => "Note"})
      end)

    assert {:ok, _, url} = load(peer, "/page")
    assert url == Peer.url(peer, "/object")
    assert targets(peer) == ["/page", "/object"]
  end

  test "HTML alternate uses its final page as the relative base" do
    peer =
      Peer.start(fn
        %{target: "/page"} ->
          Peer.redirect("/directory/page")

        %{target: "/directory/page"} ->
          Peer.html("<link rel='alternate' type='application/activity+json' href='object'>")

        %{target: "/directory/object"} ->
          Peer.json(%{"type" => "Note"})
      end)

    assert {:ok, _, url} = load(peer, "/page")
    assert url == Peer.url(peer, "/directory/object")
    assert targets(peer) == ["/page", "/directory/page", "/directory/object"]
  end

  test "twenty mixed redirect and alternate transitions succeed" do
    peer = chain_peer(20)
    assert {:ok, _, url} = load(peer, "/chain/0")
    assert url == Peer.url(peer, "/chain/20")
    assert length(Peer.requests(peer)) == 21
  end

  test "a twenty first mixed transition stops before the extra wire request" do
    peer = chain_peer(21)
    assert {:error, :document_resolution_limit} = load(peer, "/chain/0")
    assert length(Peer.requests(peer)) == 21
  end

  test "a redirect alternate cycle cannot restart a discovery budget" do
    peer =
      Peer.start(fn
        %{target: "/a"} ->
          Peer.redirect("/b")

        %{target: "/b"} ->
          Peer.html("<link rel='alternate' type='application/activity+json' href='/a'>")
      end)

    assert {:error, :document_resolution_loop} = load(peer, "/a")
    assert targets(peer) == ["/a", "/b"]
  end

  test "a cross-origin HTML alternate is refused before its request callback runs" do
    page_url = "https://8.8.8.8/page"
    alternate_url = "https://1.1.1.1/object"
    test_process = self()

    request = fn url, _accept, _budget ->
      send(test_process, {:requested_document, url})

      {:ok,
       %Tesla.Env{
         status: 200,
         url: url,
         headers: [{"content-type", "text/html"}],
         body:
           "<link rel='alternate' type='application/activity+json' " <>
             "href='#{alternate_url}'>"
       }}
    end

    assert {:error, :cross_origin_alternate} =
             Document.load(page_url, "application/ld+json, application/activity+json", request)

    assert_received {:requested_document, ^page_url}
    refute_received {:requested_document, ^alternate_url}
  end

  test "a cross-origin private HTML alternate is refused before its adapter runs" do
    peer =
      Peer.start(fn _ ->
        Peer.html(
          "<link rel='alternate' type='application/activity+json' href='http://127.0.0.1/private'>"
        )
      end)

    assert {:error, :cross_origin_alternate} = load(peer, "/page")
    assert targets(peer) == ["/page"]
  end

  test "a private redirect is refused before its adapter runs" do
    peer = Peer.start(fn _ -> Peer.redirect("http://127.0.0.1/private") end)
    assert {:error, :private_network_address} = load(peer, "/page")
    assert targets(peer) == ["/page"]
  end

  test "a Link anchor cannot substitute the context of an unrelated resource" do
    peer =
      Peer.start(fn _ ->
        Peer.html("", [
          {"link",
           "</other>; rel=alternate; type=\"application/activity+json\"; anchor=\"/unrelated\""}
        ])
      end)

    assert {:error, {:content_type, "text/html"}} = load(peer, "/page")
    assert targets(peer) == ["/page", "/page"]
  end

  test "relative redirects work when the adapter omits its response URL" do
    peer =
      Peer.start(fn
        %{target: "/directory/a"} ->
          %{Peer.redirect("b") | headers: [{"location", "b"}, {"x-fixture-omit-url", "true"}]}

        %{target: "/directory/b"} ->
          Peer.json(%{"type" => "Note"})
      end)

    assert {:ok, _, url} = load(peer, "/directory/a")
    assert url == Peer.url(peer, "/directory/b")
  end

  test "Accept negotiation retries the final URL rather than a redirect prefix" do
    peer =
      Peer.start(fn
        %{target: "/a"} ->
          Peer.redirect("/b")

        %{target: "/b", headers: headers} ->
          if List.keyfind(headers, "accept", 0) == {"accept", "application/activity+json"},
            do: Peer.json(%{"type" => "Note"}),
            else: Peer.html("")
      end)

    assert {:ok, _, _} = load(peer, "/a")
    assert targets(peer) == ["/a", "/b", "/b"]
  end

  test "Accept negotiation does not reset the physical request limit" do
    peer = Peer.start(fn _ -> Peer.html("") end)
    assert {:error, :document_request_limit} = load(peer, "/page", max_requests: 1)
    assert targets(peer) == ["/page"]
  end

  test "all response bodies share an aggregate byte budget" do
    peer = Peer.start(fn _ -> Peer.json(%{"type" => "Note"}) end)
    assert {:error, :document_body_limit} = load(peer, "/page", max_bytes: 8)
    assert length(Peer.requests(peer)) == 1
  end

  test "malformed Link syntax retains safe bounded content negotiation" do
    peer = Peer.start(fn _ -> Peer.html("", [{"link", "<broken; rel=\"alternate"}]) end)
    assert {:error, {:content_type, "text/html"}} = load(peer, "/page")
    assert targets(peer) == ["/page", "/page"]
  end

  test "a caller deadline closes the real blocked client socket" do
    peer = Peer.start(fn _ -> %{wait_for_client_close: true} end)
    assert {:error, :timeout} = load(peer, "/slow", timeout: 150)
    wait_until(fn -> Peer.closed(peer) == 1 end)
    assert targets(peer) == ["/slow"]
  end

  test "caller disappearance closes the real blocked client socket" do
    peer = Peer.start(fn _ -> %{wait_for_client_close: true} end)
    caller = spawn(fn -> load(peer, "/slow") end)
    wait_until(fn -> length(Peer.requests(peer)) == 1 end)
    Process.exit(caller, :kill)
    wait_until(fn -> Peer.closed(peer) == 1 end)
  end

  test "native object fetching resolves an alternate but still checks its identity" do
    peer = identity_peer(false)

    assert {:ok, %{"type" => "Note"}} =
             Fetcher.fetch_and_contain_remote_object_from_id(Peer.url(peer, "/page"))

    assert targets(peer) == ["/page", "/object"]
  end

  test "an alternate cannot authorize a forged object identifier" do
    peer = identity_peer(true)

    assert {:error, :object_identifier_mismatch} =
             Fetcher.fetch_and_contain_remote_object_from_id(Peer.url(peer, "/page"))
  end

  test "native queued fetching cancels deterministic document loops" do
    peer =
      Peer.start(fn _ ->
        Peer.html("<link rel='alternate' type='application/activity+json' href='/loop'>")
      end)

    url = Peer.url(peer, "/loop")
    own_cache(url)
    job = %Oban.Job{args: %{"op" => "fetch_remote", "id" => url}, attempt: 1, max_attempts: 3}
    assert {:cancel, :document_resolution_loop} = RemoteFetcherWorker.perform(job)
    assert {:ok, ttl} = Cachex.ttl(:object_cache, {:remote_object_fetch, url, []})
    assert ttl > 3_590_000 and ttl <= 3_600_000
  end

  test "generic 401 permission refusal never performs a relay signer retry" do
    clear_config([:activitypub, :sign_object_fetches], true)
    peer = Peer.start(fn _ -> %{status: 401, body: "Access denied", headers: []} end)

    assert {:error, :forbidden} =
             Fetcher.fetch_and_contain_remote_object_from_id(Peer.url(peer, "/denied"))

    assert length(Peer.requests(peer)) == 1
  end

  test "a confirmed signature retry stays at its final target" do
    clear_config([:activitypub, :sign_object_fetches], true)

    peer =
      Peer.start(fn request ->
        case request.target do
          "/a" ->
            Peer.redirect("/b")

          "/b" ->
            signature = Tesla.get_header(%Tesla.Env{headers: request.headers}, "signature") || ""

            if String.contains?(signature, "/relay"),
              do:
                Peer.json(%{
                  "id" =>
                    "http://#{Tesla.get_header(%Tesla.Env{headers: request.headers}, "host")}/b",
                  "url" =>
                    "http://#{Tesla.get_header(%Tesla.Env{headers: request.headers}, "host")}/a",
                  "type" => "Note",
                  "attributedTo" =>
                    "http://#{Tesla.get_header(%Tesla.Env{headers: request.headers}, "host")}/actor"
                }),
              else: %{status: 401, body: "authentication NOT PASSED for public key", headers: []}
        end
      end)

    assert {:ok, _} = Fetcher.fetch_and_contain_remote_object_from_id(Peer.url(peer, "/a"))
    assert targets(peer) == ["/a", "/b", "/b"]

    signatures =
      Enum.map(
        Peer.requests(peer),
        &Tesla.get_header(%Tesla.Env{headers: &1.headers}, "signature")
      )

    assert Enum.all?(signatures, &is_binary/1)
    assert Enum.at(signatures, 0) != Enum.at(signatures, 1)
    assert Enum.at(signatures, 1) != Enum.at(signatures, 2)
  end

  test "relay signer fallback cannot reopen a visited redirect cycle" do
    clear_config([:activitypub, :sign_object_fetches], true)

    peer =
      Peer.start(fn request ->
        signature = Tesla.get_header(%Tesla.Env{headers: request.headers}, "signature") || ""

        case request.target do
          "/a" ->
            Peer.redirect("/b")

          "/b" ->
            if String.contains?(signature, "/relay"),
              do: Peer.redirect("/a"),
              else: %{status: 401, body: "authentication NOT PASSED for public key", headers: []}
        end
      end)

    assert {:error, :document_resolution_loop} =
             Fetcher.fetch_and_contain_remote_object_from_id(Peer.url(peer, "/a"))

    assert targets(peer) == ["/a", "/b", "/b"]
  end

  # Unfathomably private qualification - native-161-extra-controls.exs
  # Purpose: Supply reviewed native deadline, permission and wire-signing controls.
  # Responsibilities: Reusable insertion body with exact pre-write case accounting.
  # Does not run independently, contact public peers or alter production data.

  test "a cross-origin private HTTP Link alternate is refused before its adapter runs" do
    peer =
      Peer.start(fn _ ->
        Peer.html("", [
          {"link",
           "<http://127.0.0.1/private>; rel=alternate; type=\"application/activity+json\""}
        ])
      end)

    assert {:error, :cross_origin_alternate} = load(peer, "/page")
    assert targets(peer) == ["/page"]
  end

  test "403 permission refusal never performs a relay signer retry" do
    clear_config([:activitypub, :sign_object_fetches], true)
    peer = Peer.start(fn _ -> %{status: 403, body: "Blocked", headers: []} end)

    assert {:error, :forbidden} =
             Fetcher.fetch_and_contain_remote_object_from_id(Peer.url(peer, "/denied"))

    assert length(Peer.requests(peer)) == 1
  end

  test "both confirmed signer attempts share one native caller deadline" do
    clear_config([:activitypub, :sign_object_fetches], true)
    clear_config([:http, :document_timeout], 900)

    # Key enrollment is not the retry timing fixture. Pre-create identities;
    # the real per-attempt cryptographic signing remains inside the deadline.
    # Leave 300ms of signing/scheduling headroom on the shared QA CPU. Two
    # 600ms responses still cannot fit inside the single 900ms budget.
    Pleroma.Web.ActivityPub.InternalFetchActor.get_actor()
    Pleroma.Web.ActivityPub.Relay.get_actor()

    peer =
      Peer.start(fn _ ->
        %{
          status: 401,
          body: "authentication NOT PASSED for public key",
          headers: [],
          delay_ms: 600
        }
      end)

    started = System.monotonic_time(:millisecond)

    assert {:error, :timeout} =
             Fetcher.fetch_and_contain_remote_object_from_id(Peer.url(peer, "/slow"))

    assert System.monotonic_time(:millisecond) - started < 1_900
    assert targets(peer) == ["/slow", "/slow"]
    Process.sleep(650)
    assert targets(peer) == ["/slow", "/slow"]
  end

  test "every redirect and alternate signature verifies its actual query target" do
    clear_config([:activitypub, :sign_object_fetches], true)

    peer =
      Peer.start(fn request ->
        base = "http://#{Tesla.get_header(%Tesla.Env{headers: request.headers}, "host")}"

        case request.target do
          "/a?from=home" ->
            Peer.redirect("/b?step=one")

          "/b?step=one" ->
            Peer.html(
              "<link rel='alternate' type='application/activity+json' href='/c?part=two'>"
            )

          "/c?part=two" ->
            Peer.json(%{
              "id" => base <> "/c?part=two",
              "url" => base <> "/a?from=home",
              "type" => "Note",
              "attributedTo" => base <> "/actor"
            })
        end
      end)

    assert {:ok, _} =
             Fetcher.fetch_and_contain_remote_object_from_id(Peer.url(peer, "/a?from=home"))

    assert targets(peer) == ["/a?from=home", "/b?step=one", "/c?part=two"]
    assert Enum.all?(Peer.requests(peer), &valid_wire_signature?/1)
  end

  defp valid_wire_signature?(request) do
    signature = Tesla.get_header(%Tesla.Env{headers: request.headers}, "signature")
    fields = Regex.scan(~r/([A-Za-z]+)="([^"]*)"/, signature)
    fields = Map.new(fields, fn [_match, key, value] -> {key, value} end)
    actor_id = fields["keyId"] |> String.split("#", parts: 2) |> hd()
    actor = Pleroma.User.get_cached_by_ap_id(actor_id)
    {:ok, _private, public} = Pleroma.Keys.keys_from_pem(actor.keys)

    signing_input =
      fields["headers"]
      |> String.split(" ", trim: true)
      |> Enum.map_join("\n", fn
        "(request-target)" -> "(request-target): get #{request.target}"
        key -> "#{key}: #{Tesla.get_header(%Tesla.Env{headers: request.headers}, key)}"
      end)

    :public_key.verify(signing_input, :sha256, Base.decode64!(fields["signature"]), public)
  end

  # end of native-161-extra-controls.exs

  defp load(peer, path, options \\ []) do
    Document.load(
      Peer.url(peer, path),
      "application/ld+json, application/activity+json",
      fn url, accept, budget ->
        HTTP.get(url, [{"accept", accept}],
          pool: :federation,
          follow_redirect: false,
          force_redirect: false,
          document_budget: budget,
          redirect_middleware: [
            {Pleroma.Tesla.Middleware.FederationRedirect,
             signer: {Fetcher, :resign_fetch_request, [nil]},
             document_budget: budget,
             max_redirects: 20},
            {Pleroma.Tesla.Middleware.DocumentBudget, budget: budget}
          ]
        )
      end,
      options
    )
  end

  defp chain_peer(last) do
    Peer.start(fn %{target: "/chain/" <> number} ->
      step = String.to_integer(number)

      cond do
        step == last ->
          Peer.json(%{"type" => "Note"})

        rem(step, 2) == 0 ->
          Peer.redirect("/chain/#{step + 1}")

        true ->
          Peer.html(
            "<link rel='alternate' type='application/activity+json' href='/chain/#{step + 1}'>"
          )
      end
    end)
  end

  defp identity_peer(forged?) do
    Peer.start(fn request ->
      base = "http://#{Tesla.get_header(%Tesla.Env{headers: request.headers}, "host")}"

      case request.target do
        "/page" ->
          Peer.html("<link rel='alternate' type='application/activity+json' href='/object'>")

        "/object" ->
          Peer.json(%{
            "id" => base <> if(forged?, do: "/forged", else: "/object"),
            "url" => base <> if(forged?, do: "/unrelated", else: "/page"),
            "type" => "Note",
            "attributedTo" => base <> "/actor"
          })
      end
    end)
  end

  defp targets(peer), do: Enum.map(Peer.requests(peer), & &1.target)

  defp wait_until(check, attempts \\ 100)
  defp wait_until(_check, 0), do: flunk("Owned wire state did not settle")

  defp wait_until(check, attempts) do
    if check.(),
      do: :ok,
      else:
        (
          Process.sleep(10)
          wait_until(check, attempts - 1)
        )
  end

  defp own_cache(url) do
    on_exit(fn -> Cachex.del(:object_cache, {:remote_object_fetch, url, []}) end)
  end
end

# end of activitypub_document_test.exs
