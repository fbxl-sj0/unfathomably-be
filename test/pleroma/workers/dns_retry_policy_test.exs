# Unfathomably BE - dns_retry_policy_test.exs
# Purpose: Keep real DNS failures retryable without weakening destination policy.
# Responsibilities: worker outcomes, actual failure-cache TTL and SQL janitor limits.
# Does not contact public peers, publish activities or mock successful resolution.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.DNSRetryPolicyTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.NativeDNSFixture, as: DNSFixture
  alias Pleroma.NativeSignatureFixture, as: SignatureFixture
  alias Pleroma.Object.Fetcher
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.Federation.Churn
  alias Pleroma.Workers.Cron.ObanCleanupWorker
  alias Pleroma.Workers.PublisherWorker
  alias Pleroma.Workers.ReceiverWorker
  alias Pleroma.Workers.RemoteFetcherWorker

  defmodule PublisherProbe do
    def publish_one(%{inbox: inbox}), do: Pleroma.HTTP.post(inbox, "{}")
  end

  defmodule WrappedPublisherProbe do
    def publish_one(%{inbox: inbox}), do: {:error, Pleroma.HTTP.post(inbox, "{}")}
  end

  setup do
    clear_config(:env, :prod)
    clear_config([:instance, :federating], true)
    clear_config([:http, :private_address_allowlist], [])
    clear_config([:http, :dns_timeout], 500)
    clear_config([:activitypub, :sign_object_fetches], false)

    # Reuse the real Cachex/SQL-safe interface from signature qualification.
    # The adapter must never run: each request stops at owned DNS or address
    # validation, not an artificial successful HTTP response.
    signature = SignatureFixture.start()
    Tesla.Mock.mock(fn _request -> raise "DNS policy unexpectedly invoked its HTTP adapter" end)
    {:ok, signature: signature}
  end

  test "remote object fetch retries a real temporary DNS failure" do
    url = unresolved_url()
    assert {:error, :unresolvable_address} = RemoteFetcherWorker.perform(fetch_job(url, 1))
  end

  test "remote object fetch stops DNS retries at its configured attempt budget" do
    url = unresolved_url()

    assert {:cancel, {:transport_retries_exhausted, :unresolvable_address}} =
             RemoteFetcherWorker.perform(fetch_job(url, 3))
  end

  test "quote hydration retains retryable DNS work" do
    url = unresolved_url()
    job = fetch_job(url, 1)
    job = %{job | args: Map.put(job.args, "op", "fetch_quote")}
    assert {:error, :unresolvable_address} = RemoteFetcherWorker.perform(job)
  end

  test "incoming actor discovery retries a real temporary DNS failure" do
    assert {:error, :unresolvable_address} =
             ReceiverWorker.perform(incoming_job(unresolved_url(), 1))
  end

  test "incoming actor discovery stops DNS retries after three attempts" do
    assert {:cancel, {:transport_retries_exhausted, {:error, :unresolvable_address}}} =
             ReceiverWorker.perform(incoming_job(unresolved_url(), 3))
  end

  test "incoming discovery still refuses a private actor destination" do
    assert {:cancel, :private_network_address} =
             ReceiverWorker.perform(incoming_job("https://127.0.0.1/actors/alice", 1))
  end

  test "actor lookup preserves a real DNS failure rather than inventing not found" do
    assert {:error, :unresolvable_address} = User.get_or_fetch_by_ap_id(unresolved_url())
  end

  test "actor lookup preserves a private destination refusal" do
    assert {:error, :private_network_address} =
             User.get_or_fetch_by_ap_id("https://127.0.0.1/actors/alice")
  end

  test "cached actors remain usable without a successful DNS lookup", %{signature: signature} do
    user = SignatureFixture.persist_actor(signature, signature.rsa)
    dns = DNSFixture.start(%{inet: :servfail})
    assert {:ok, %{id: id}} = User.get_or_fetch_by_ap_id(user.ap_id)
    assert id == user.id
    assert DNSFixture.requests(dns) == []
  end

  test "invalid actor lookup inputs retain their existing not found response" do
    assert {:error, :not_found} = User.get_or_fetch_by_ap_id(nil)

    assert {:error, :not_found} =
             User.get_or_fetch_by_ap_id(%{"id" => "https://example.com/actor"})
  end

  test "outbound delivery retains a flat real DNS failure" do
    assert {:error, :unresolvable_address} =
             PublisherWorker.perform(publisher_job(PublisherProbe, unresolved_url()))
  end

  test "outbound delivery retains a wrapped real DNS failure" do
    assert {:error, {:error, :unresolvable_address}} =
             PublisherWorker.perform(publisher_job(WrappedPublisherProbe, unresolved_url()))
  end

  test "outbound delivery still cancels a private destination" do
    assert {:cancel, :private_network_address} =
             PublisherWorker.perform(publisher_job(PublisherProbe, "https://127.0.0.1/inbox"))
  end

  test "unresolvable DNS is not a deterministic transport rejection" do
    refute Churn.terminal_transport_error?(:unresolvable_address)
  end

  test "NXDOMAIN remains recoverable during the bounded retry window" do
    refute Churn.terminal_transport_error?(:nxdomain)
  end

  test "nested DNS failure context remains retryable" do
    refute Churn.terminal_transport_error?({:error, {:actor, {:error, :unresolvable_address}}})
  end

  test "private network refusal remains a terminal transport rejection" do
    assert Churn.terminal_transport_error?({:error, :private_network_address})
  end

  test "invalid TLS certificates remain terminal" do
    assert Churn.terminal_transport_error?({:error, {:tls_alert, {:bad_certificate, "invalid"}}})
  end

  test "real DNS failure uses the short actual Cachex failure TTL" do
    url = unresolved_url()
    assert {:error, :unresolvable_address} = Fetcher.fetch_object_from_id(url)

    assert {:ok, {:error, :unresolvable_address}} =
             Cachex.get(:object_cache, fetch_cache_key(url))

    assert {:ok, ttl} = Cachex.ttl(:object_cache, fetch_cache_key(url))
    assert ttl > 10_000 and ttl <= 15_000
  end

  test "private destination refusal retains the long actual failure TTL" do
    url = "https://127.0.0.1/objects/#{System.unique_integer([:positive])}"
    own_fetch_cache(url)
    assert {:error, :private_network_address} = Fetcher.fetch_object_from_id(url)
    assert {:ok, ttl} = Cachex.ttl(:object_cache, fetch_cache_key(url))
    assert ttl > 3_590_000 and ttl <= 3_600_000
  end

  test "SQL janitor preserves DNS retries below the receiver budget" do
    job = retry_row("Pleroma.Workers.ReceiverWorker", "federator_incoming", 2)
    assert ObanCleanupWorker.discard_exhausted_receiver_transport_retries() == 0
    assert Repo.get!(Oban.Job, job.id).state == "retryable"
  end

  test "SQL janitor discards DNS retries only once the receiver budget is exhausted" do
    job = retry_row("Pleroma.Workers.ReceiverWorker", "federator_incoming", 3)
    assert ObanCleanupWorker.discard_exhausted_receiver_transport_retries() == 1
    assert Repo.get!(Oban.Job, job.id).state == "discarded"
  end

  test "SQL janitor cannot discard a DNS lookup that is executing" do
    job = retry_row("Pleroma.Workers.ReceiverWorker", "federator_incoming", 3, "executing")
    assert ObanCleanupWorker.discard_exhausted_receiver_transport_retries() == 0
    assert Repo.get!(Oban.Job, job.id).state == "executing"
  end

  test "fixed-exception cleanup does not mistake fresh DNS retries for obsolete work" do
    incoming = retry_row("Pleroma.Workers.ReceiverWorker", "federator_incoming", 1)
    fetch = retry_row("Pleroma.Workers.RemoteFetcherWorker", "remote_fetcher", 1)
    assert ObanCleanupWorker.discard_fixed_federation_exception_retries() == 0
    assert Repo.get!(Oban.Job, incoming.id).state == "retryable"
    assert Repo.get!(Oban.Job, fetch.id).state == "retryable"
  end

  defp unresolved_url do
    fixture = DNSFixture.start(%{inet: :servfail})
    url = "https://#{fixture.host}/objects/one"
    own_fetch_cache(url)
    url
  end

  defp fetch_cache_key(url), do: {:remote_object_fetch, url, []}

  defp own_fetch_cache(url) do
    on_exit(fn ->
      Cachex.del(:object_cache, fetch_cache_key(url))
    end)
  end

  defp fetch_job(url, attempt) do
    %Oban.Job{args: %{"op" => "fetch_remote", "id" => url}, attempt: attempt, max_attempts: 3}
  end

  defp incoming_job(url, attempt) do
    actor = URI.merge(url, "/actors/alice") |> URI.to_string()

    params = %{
      "id" => actor <> "/announces/one",
      "type" => "Announce",
      "actor" => actor,
      "object" => url,
      "to" => ["https://www.w3.org/ns/activitystreams#Public"],
      "cc" => []
    }

    %Oban.Job{
      args: %{"op" => "incoming_ap_doc", "params" => params},
      attempt: attempt,
      max_attempts: 20
    }
  end

  defp publisher_job(module, inbox) do
    %Oban.Job{
      args: %{
        "op" => "publish_one",
        "module" => Atom.to_string(module),
        "params" => %{"inbox" => inbox}
      },
      attempt: 1,
      max_attempts: 3
    }
  end

  defp retry_row(worker, queue, attempt, state \\ "retryable") do
    Repo.insert!(%Oban.Job{
      worker: worker,
      queue: queue,
      args: %{},
      state: state,
      attempt: attempt,
      max_attempts: 20,
      errors: [%{"attempt" => attempt, "error" => "{:error, :unresolvable_address}"}]
    })
  end
end

# end of dns_retry_policy_test.exs
