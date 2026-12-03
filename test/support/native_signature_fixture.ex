# Unfathomably BE - native_signature_fixture.ex
# Builds real RSA/Ed25519 requests and owns private actor/cache/fetch fixtures.
# Responsibilities: independent wire bytes, counted requests and exact teardown.
# Does not authenticate through mocked verifier results or perform live requests.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.NativeSignatureFixture do
  alias Pleroma.CachexProxy
  alias Pleroma.HTTP.MessageSignatures
  alias Pleroma.Keys
  alias Pleroma.NativeDNSFixture
  alias Pleroma.Signature

  import ExUnit.Callbacks, only: [on_exit: 1]
  import Mox
  import Pleroma.Factory

  @cache :shared_signature_key_cache
  @maximum_requests 64

  def start do
    # The HTTP adapter is owned, but address admission still uses real DNS.
    # Serve both families explicitly; do not weaken public-address validation
    # or rely on an unresolvable reserved hostname reaching the adapter.
    dns =
      NativeDNSFixture.start(%{
        inet: {:addresses, [{8, 8, 8, 8}]},
        inet6: {:addresses, []}
      })

    host = dns.host
    actor_id = "https://#{host}/users/alice"

    {:ok, state} =
      Agent.start(fn ->
        %{requests: [], keys: MapSet.new(), users: MapSet.new(), responses: %{}}
      end)

    on_exit(fn -> stop(state) end)

    {:ok, private_key, public_key} = Keys.keys_from_pem(build(:user).keys)

    rsa = %{
      family: :rsa,
      private: private_key,
      public: public_key,
      pem:
        :public_key.pem_encode([:public_key.pem_entry_encode(:SubjectPublicKeyInfo, public_key)])
    }

    {ed_public, ed_private} = :crypto.generate_key(:eddsa, :ed25519)

    ed25519 = %{
      family: :ed25519,
      private: ed_private,
      public: {:ed25519, ed_public},
      pem: Keys.ed25519_public_key_to_pem(ed_public)
    }

    fixture = %{
      state: state,
      host: host,
      actor_id: actor_id,
      key_id: actor_id <> "#main-key",
      rsa: rsa,
      ed25519: ed25519
    }

    # Owned lookups inherit the standard Task caller chain. Keep this mock
    # process-local rather than changing HTTP dispatch for the whole test VM.
    Tesla.Mock.mock(fn request ->
      Agent.get_and_update(state, fn current ->
        requests = current.requests ++ [{request.method, request.url}]

        if length(requests) > @maximum_requests,
          do: raise("Native signature fixture request budget exceeded")

        response = Map.get(current.responses, request.url, {404, ""})
        {response, %{current | requests: requests}}
      end)
      |> then(fn {status, body} ->
        %Tesla.Env{
          status: status,
          url: request.url,
          body: body,
          headers: [{"content-type", "application/activity+json"}]
        }
      end)
    end)

    wire_cache(fixture)
    stub(Pleroma.StubbedHTTPSignaturesMock, :validate_conn, &HTTPSignatures.validate_conn/1)
    fixture
  end

  def persist_actor(fixture, material, opts \\ []) do
    user =
      insert(:user,
        local: false,
        keys: nil,
        ap_id: fixture.actor_id,
        nickname: "alice@#{fixture.host}",
        public_key: Keyword.get(opts, :pem, material.pem),
        public_key_history: Keyword.get(opts, :history, []),
        last_refreshed_at: Keyword.get(opts, :refreshed_at, NaiveDateTime.utc_now())
      )

    Agent.update(fixture.state, fn state ->
      %{state | users: MapSet.put(state.users, "id:#{user.id}")}
    end)

    user
  end

  def serve_actor(fixture, material) do
    actor = %{
      "@context" => ["https://www.w3.org/ns/activitystreams", "https://w3id.org/security/v1"],
      "id" => fixture.actor_id,
      "type" => "Person",
      "preferredUsername" => "alice",
      "name" => "Signature fixture",
      "inbox" => fixture.actor_id <> "/inbox",
      "outbox" => fixture.actor_id <> "/outbox",
      "followers" => fixture.actor_id <> "/followers",
      "following" => fixture.actor_id <> "/following",
      "publicKey" => %{
        "id" => fixture.key_id,
        "owner" => fixture.actor_id,
        "publicKeyPem" => material.pem
      }
    }

    responses =
      Map.new(["followers", "following"], fn name ->
        id = fixture.actor_id <> "/" <> name

        {id,
         {200,
          Jason.encode!(%{
            "id" => id,
            "type" => "OrderedCollection",
            "totalItems" => 0,
            "orderedItems" => []
          })}}
      end)

    responses = Map.put(responses, fixture.actor_id, {200, Jason.encode!(actor)})
    Agent.update(fixture.state, &%{&1 | responses: Map.merge(&1.responses, responses)})
    :ok
  end

  def fail_actor(fixture, status) do
    Agent.update(
      fixture.state,
      &%{&1 | responses: Map.put(&1.responses, fixture.actor_id, {status, ""})}
    )
  end

  def request(fixture, material, opts \\ []) do
    method = Keyword.get(opts, :method, "POST")
    path = "/signature-policy"
    body = Jason.encode!(%{"type" => "Create", "actor" => fixture.actor_id})
    digest = MessageSignatures.content_digest(body)
    authority = Keyword.get(opts, :authority, "www.example.com")
    scheme = Pleroma.Web.Endpoint.url() |> URI.parse() |> Map.fetch!(:scheme)
    target = "#{scheme}://#{authority}#{path}"
    created = Keyword.get(opts, :created, System.system_time(:second))

    algorithm =
      Keyword.get(
        opts,
        :algorithm,
        if(material.family == :rsa, do: "rsa-v1_5-sha256", else: "ed25519")
      )

    algorithm_parameter = if is_nil(algorithm), do: "", else: ";alg=\"#{algorithm}\""
    key_id = Keyword.get(opts, :key_id, fixture.key_id)

    parameters =
      "(\"@method\" \"@target-uri\" \"content-digest\");created=#{created};keyid=\"#{key_id}\"#{algorithm_parameter}"

    # Construct the RFC 9421 base independently of the production parser. This
    # permits genuinely signed wrong-family labels, not merely tampered labels.
    base =
      "\"@method\": #{method}\n\"@target-uri\": #{target}\n\"content-digest\": #{digest}\n\"@signature-params\": #{parameters}"

    signature = sign_bytes(material, base)
    conn = Plug.Test.conn(method, path, body)

    %{
      conn
      | req_headers: [
          {"host", authority},
          {"content-digest", digest},
          {"signature-input", "sig1=#{parameters}"},
          {"signature", "sig1=:#{Base.encode64(signature)}:"}
        ]
    }
    |> Plug.Conn.assign(:content_digest_valid, Keyword.get(opts, :digest_valid, true))
  end

  def legacy_request(fixture, material) do
    conn = Plug.Test.conn("GET", "/signature-policy")

    headers = %{
      "host" => conn.host,
      "date" => Signature.signed_date(),
      "(request-target)" => "get /signature-policy"
    }

    signed_headers = ["(request-target)", "host", "date"]
    bytes = HTTPSignatures.build_signing_string(headers, signed_headers)
    encoded = Base.encode64(sign_bytes(material, bytes))

    signature =
      "keyId=\"#{fixture.key_id}\",headers=\"#{Enum.join(signed_headers, " ")}\",signature=\"#{encoded}\""

    %{
      conn
      | req_headers: [{"host", conn.host}, {"date", headers["date"]}, {"signature", signature}]
    }
  end

  def dictionary(conn, labels) do
    [input] = Plug.Conn.get_req_header(conn, "signature-input")
    [signature] = Plug.Conn.get_req_header(conn, "signature")
    input_value = String.replace_prefix(input, "sig1=", "")
    signature_value = String.replace_prefix(signature, "sig1=", "")

    conn
    |> Plug.Conn.put_req_header(
      "signature-input",
      Enum.map_join(labels, ", ", &"#{&1}=#{input_value}")
    )
    |> Plug.Conn.put_req_header(
      "signature",
      Enum.map_join(labels, ", ", &"#{&1}=#{signature_value}")
    )
  end

  def actor_fetches(fixture), do: Enum.count(requests(fixture), &(&1 == {:get, fixture.actor_id}))
  def requests(fixture), do: Agent.get(fixture.state, & &1.requests)
  def claim_key(fixture), do: {Signature, :algorithm_family_refresh, fixture.actor_id}
  def claim_cache, do: @cache

  defp sign_bytes(%{family: :rsa, private: key}, bytes), do: :public_key.sign(bytes, :sha256, key)

  defp sign_bytes(%{family: :ed25519, private: key}, bytes),
    do: :crypto.sign(:eddsa, :none, bytes, [key, :ed25519])

  defp wire_cache(fixture) do
    stub(Pleroma.CachexMock, :get, fn cache, key ->
      own_key(fixture, cache, key)
      Cachex.get(cache, key)
    end)

    stub(Pleroma.CachexMock, :put, fn cache, key, value ->
      own_key(fixture, cache, key)
      Cachex.put(cache, key, value)
    end)

    stub(Pleroma.CachexMock, :put, fn cache, key, value, options ->
      own_key(fixture, cache, key)
      Cachex.put(cache, key, value, options)
    end)

    stub(Pleroma.CachexMock, :del, fn cache, key ->
      own_key(fixture, cache, key)
      Cachex.del(cache, key)
    end)

    stub(Pleroma.CachexMock, :fetch, fn cache, key, fallback ->
      own_key(fixture, cache, key)

      if cache == @cache,
        do: Cachex.fetch(cache, key, fallback),
        else: CachexProxy.fetch(cache, key, fallback)
    end)

    stub(Pleroma.CachexMock, :fetch!, fn cache, key, fallback ->
      own_key(fixture, cache, key)
      CachexProxy.fetch!(cache, key, fallback)
    end)
  end

  def own_key(fixture, cache, key) do
    Agent.update(fixture.state, fn state ->
      if owned_key?(key, fixture.host) or MapSet.member?(state.users, key),
        do: %{state | keys: MapSet.put(state.keys, {cache, key})},
        else: state
    end)

    :ok
  end

  defp owned_key?(key, host) when is_binary(key),
    do: String.valid?(key) and String.contains?(key, host)

  defp owned_key?(key, host) when is_tuple(key),
    do: key |> Tuple.to_list() |> Enum.any?(&owned_key?(&1, host))

  defp owned_key?(_key, _host), do: false

  defp stop(state) do
    if Process.alive?(state) do
      keys = Agent.get(state, & &1.keys)
      Enum.each(keys, fn {cache, key} -> Cachex.del(cache, key) end)
      Agent.stop(state)
    end
  end
end

# end of native_signature_fixture.ex
