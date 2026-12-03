# Project: Unfathomably HTTP signature cache qualification
# File: signature_shared_key_cache_test.exs
# Purpose: Exercise shared-key single-flight and hostile refresh budgets.
# Responsibilities: Real Ed25519 requests, rotation and concurrent cold lookups.
# Does not contact live peers, create production activity or weaken delegation.
defmodule Pleroma.SignatureSharedKeyCacheTest do
  use Pleroma.DataCase

  import Pleroma.Factory

  alias Pleroma.Keys
  alias Pleroma.Signature
  alias Pleroma.StubbedHTTPSignaturesMock, as: HTTPSignaturesMock
  alias Pleroma.User

  @cache :shared_signature_key_cache

  setup do
    clear_config([:instance, :federating], true)
    clear_config([:activitypub, :public_key_refetch_cooldown_seconds], 300)

    # Global Tesla mocks belong to the test supervisor. That owner stops them
    # before on_exit callbacks, where starting another mock is not permitted.

    :ok
  end

  test "repeated hostile signatures refresh one cached key only once" do
    fixture = fixture()
    {_wrong_public_key, wrong_private_key} = :crypto.generate_key(:eddsa, :ed25519)
    conn = signed_conn(fixture, wrong_private_key)
    Mox.expect(HTTPSignaturesMock, :validate_conn, 5, fn _conn -> false end)

    assert Signature.fetch_public_key(conn) == {:ok, {:ed25519, fixture.public_key}}

    for _attempt <- 1..5 do
      refute Signature.validate_signature(conn)
    end

    assert requests(fixture) == 4
  end

  test "a cached key rotation remains recoverable on the first failed verification" do
    fixture = fixture()
    {new_public_key, new_private_key} = :crypto.generate_key(:eddsa, :ed25519)
    old_conn = signed_conn(fixture, fixture.private_key)
    assert Signature.fetch_public_key(old_conn) == {:ok, {:ed25519, fixture.public_key}}

    Agent.update(fixture.agent, &Map.put(&1, :public_key, new_public_key))
    Mox.expect(HTTPSignaturesMock, :validate_conn, fn _conn -> false end)

    assert Signature.validate_signature_identity(signed_conn(fixture, new_private_key)) ==
             {:ok, fixture.actor_id}

    assert requests(fixture) == 4
  end

  test "an occupied refresh allowance does not refetch for a hostile signature" do
    fixture = fixture()
    {_wrong_public_key, wrong_private_key} = :crypto.generate_key(:eddsa, :ed25519)
    conn = signed_conn(fixture, wrong_private_key)
    assert Signature.fetch_public_key(conn) == {:ok, {:ed25519, fixture.public_key}}
    occupy_refresh(fixture)
    Mox.expect(HTTPSignaturesMock, :validate_conn, fn _conn -> false end)

    refute Signature.validate_signature(conn)
    assert requests(fixture) == 2
  end

  test "a valid cached signature does not need the refresh allowance" do
    fixture = fixture()
    conn = signed_conn(fixture, fixture.private_key)
    assert Signature.fetch_public_key(conn) == {:ok, {:ed25519, fixture.public_key}}
    occupy_refresh(fixture)
    Mox.expect(HTTPSignaturesMock, :validate_conn, fn _conn -> false end)

    assert Signature.validate_signature(conn)
    assert requests(fixture) == 2
  end

  test "ordinary cache expiry recovers rotation even while forced refresh is limited" do
    fixture = fixture()
    old_conn = signed_conn(fixture, fixture.private_key)
    assert Signature.fetch_public_key(old_conn) == {:ok, {:ed25519, fixture.public_key}}
    occupy_refresh(fixture)

    {new_public_key, new_private_key} = :crypto.generate_key(:eddsa, :ed25519)
    Agent.update(fixture.agent, &Map.put(&1, :public_key, new_public_key))
    # Expire only the material entry, not the independent hostile-input budget.
    # This models natural TTL eviction without slowing the suite with a sleep.
    Cachex.del(@cache, {fixture.actor_id, fixture.key_id})
    Mox.expect(HTTPSignaturesMock, :validate_conn, fn _conn -> false end)

    assert Signature.validate_signature(signed_conn(fixture, new_private_key))
    assert requests(fixture) == 4
  end

  test "concurrent cold requests share one authoritative two-document lookup" do
    fixture = fixture()
    conn = signed_conn(fixture, fixture.private_key)
    owner = self()
    cache = @cache
    cache_key = {fixture.actor_id, fixture.key_id}

    # The ordinary cache test proxy executes fallbacks in the caller. Exercise
    # production Courier for this key so the measured concurrency is real.
    Mox.stub(Pleroma.CachexMock, :fetch, fn
      ^cache, ^cache_key, fallback ->
        Cachex.fetch(cache, cache_key, fallback)

      other_cache, other_key, fallback ->
        Pleroma.CachexProxy.fetch(other_cache, other_key, fallback)
    end)

    Mox.expect(HTTPSignaturesMock, :validate_conn, 5, fn _conn -> false end)

    tasks =
      for _request <- 1..5 do
        Task.async(fn ->
          receive do
            :verify -> Signature.validate_signature(conn)
          end
        end)
      end

    for task <- tasks do
      Mox.allow(HTTPSignaturesMock, owner, task.pid)
      Ecto.Adapters.SQL.Sandbox.allow(Pleroma.Repo, owner, task.pid)
    end

    Enum.each(tasks, &send(&1.pid, :verify))
    assert Enum.all?(tasks, &Task.await(&1, 10_000))
    assert requests(fixture) == 2
  end

  defp fixture do
    token = System.unique_integer([:positive])
    actor_id = "https://shared-key-cache.example/actors/#{token}"
    key_id = "https://shared-key-cache.example/keys/#{token}"
    {public_key, private_key} = :crypto.generate_key(:eddsa, :ed25519)

    user =
      insert(:user,
        local: false,
        ap_id: actor_id,
        public_key: Keys.ed25519_public_key_to_pem(public_key),
        last_refreshed_at: NaiveDateTime.utc_now()
      )

    # Failed-signature fallbacks must exercise an existing actor, not introduce
    # unrelated actor-discovery requests into the measured key-document budget.
    assert %User{} = User.get_cached_by_ap_id(user.ap_id)

    agent =
      start_supervised!(%{
        id: {:key_fixture, token},
        start: {Agent, :start_link, [fn -> %{public_key: public_key, requests: 0} end]}
      })

    Tesla.Mock.mock_global(fn
      %{method: :get, url: ^key_id} ->
        current =
          Agent.get_and_update(agent, fn state ->
            {state.public_key, Map.update!(state, :requests, &(&1 + 1))}
          end)

        # Hold the first lookup long enough for concurrent callers to encounter
        # the same miss, rather than making the test depend on thread scheduling.
        Process.sleep(50)

        %Tesla.Env{
          method: :get,
          status: 200,
          url: key_id,
          headers: [{"content-type", "application/ld+json"}],
          body:
            Jason.encode!(%{
              "id" => key_id,
              "isShared" => true,
              "owner" => "https://shared-key-cache.example",
              "publicKeyPem" => Keys.ed25519_public_key_to_pem(current)
            })
        }

      %{method: :get, url: ^actor_id} ->
        Agent.update(agent, &Map.update!(&1, :requests, fn count -> count + 1 end))

        %Tesla.Env{
          method: :get,
          status: 200,
          url: actor_id,
          headers: [{"content-type", "application/activity+json"}],
          body: Jason.encode!(%{"id" => actor_id, "publicKey" => key_id})
        }

      env ->
        flunk("Unexpected HTTP request in shared-key fixture: #{inspect(env.url)}")
    end)

    on_exit(fn ->
      Cachex.del(@cache, {actor_id, key_id})
      Cachex.del(@cache, {Signature, :shared_key_refresh, actor_id, key_id})
    end)

    %{
      actor_id: actor_id,
      key_id: key_id,
      public_key: public_key,
      private_key: private_key,
      agent: agent
    }
  end

  defp requests(fixture), do: Agent.get(fixture.agent, & &1.requests)

  defp occupy_refresh(fixture) do
    Cachex.put(
      @cache,
      {Signature, :shared_key_refresh, fixture.actor_id, fixture.key_id},
      make_ref(),
      expire: :timer.minutes(5)
    )
  end

  defp signed_conn(fixture, private_key) do
    date = Signature.signed_date()
    digest = "SHA-256=" <> Base.encode64(:crypto.hash(:sha256, "{}"))
    signed_headers = ["(request-target)", "host", "date", "digest", "activitypub-actor"]

    values = %{
      "(request-target)" => "post /inbox",
      "host" => "local.example",
      "date" => date,
      "digest" => digest,
      "activitypub-actor" => fixture.actor_id
    }

    encoded_signature =
      values
      |> HTTPSignatures.build_signing_string(signed_headers)
      |> then(&:crypto.sign(:eddsa, :none, &1, [private_key, :ed25519]))
      |> Base.encode64()

    signature =
      ~s(keyId="#{fixture.key_id}",algorithm="hs2019",) <>
        ~s(headers="#{Enum.join(signed_headers, " ")}",signature="#{encoded_signature}")

    %Plug.Conn{
      method: "POST",
      request_path: "/inbox",
      query_string: "",
      req_headers: [
        {"host", "local.example"},
        {"date", date},
        {"digest", digest},
        {"activitypub-actor", fixture.actor_id},
        {"signature", signature}
      ]
    }
  end
end

# end of signature_shared_key_cache_test.exs
