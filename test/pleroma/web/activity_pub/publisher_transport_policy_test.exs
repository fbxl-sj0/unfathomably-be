# Unfathomably BE - publisher_transport_policy_test.exs
# Purpose: distinguish address policy, signing and transport delivery outcomes.
# Responsibilities: real address admission/DNS, SQL health and bounded retries.
# Does not contact public peers, publish fixtures or change production state.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.PublisherTransportPolicyTest do
  use Pleroma.Web.ConnCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.HTTP.RemoteDocument
  alias Pleroma.HTTP.SignatureNegotiation
  alias Pleroma.Instances.Instance
  alias Pleroma.NativeDNSFixture
  alias Pleroma.Repo
  alias Pleroma.Signature
  alias Pleroma.Web.ActivityPub.Publisher

  setup do
    clear_config(:env, :dev)
    clear_config([:instance, :federating], true)
    clear_config([:http, :private_address_allowlist], [])
    Tesla.Mock.mock(fn env -> flunk("Unexpected adapter request: #{env.method} #{env.url}") end)
    {:ok, actor: insert(:user)}
  end

  for {host, authority} <- [
        {"127.0.0.1", "127.0.0.1"},
        {"::1", "[::1]"},
        {"192.168.250.1", "192.168.250.1"}
      ] do
    test "private destination #{host} cannot alter healthy host state", %{actor: actor} do
      host = unquote(host)
      inbox = "https://#{unquote(authority)}/inbox"
      peer(host)
      before = health(host)
      remember(inbox)

      assert {:cancel, :private_network_address} = Publisher.publish_one(params(actor, inbox))
      assert health(host) == before
      assert SignatureNegotiation.prefers_rfc9421?(inbox)
    end
  end

  test "credentialed destination is a policy refusal, not an unreachable host", %{actor: actor} do
    peer("1.0.0.1")
    before = health("1.0.0.1")

    assert {:cancel, :invalid_address} =
             Publisher.publish_one(params(actor, "https://credential@1.0.0.1/inbox"))

    assert health("1.0.0.1") == before
  end

  test "a refused unknown private endpoint cannot create false failure history", %{actor: actor} do
    host = "10.245.#{rem(System.unique_integer([:positive]), 254) + 1}.7"
    refute Repo.get_by(Instance, host: host)

    assert {:cancel, :private_network_address} =
             Publisher.publish_one(params(actor, "https://#{host}/inbox"))

    case health(host) do
      [] ->
        :ok

      [[nil, metadata]] ->
        fields = Jason.decode!(metadata || "{}")
        assert fields["failure_count"] in [nil, 0]
        assert fields["backoff_until"] == nil
        assert fields["delivery_endpoints"] in [nil, []]
    end
  end

  for reason <- [:invalid_address, :private_network_address], wrapped <- [false, true] do
    test "#{reason} wrapped=#{wrapped} remains terminal without changing health", %{actor: actor} do
      dns = public_dns()
      inbox = "https://#{dns.host}/inbox"
      before = health(dns.host)
      reason = unquote(reason)
      result = if unquote(wrapped), do: {:error, {:error, reason}}, else: {:error, reason}

      with_mock RemoteDocument, [:passthrough], post: fn _, _, _, _ -> result end do
        assert {:cancel, ^reason} = Publisher.publish_one(params(actor, inbox))
      end

      assert health(dns.host) == before
    end
  end

  for response <- [:nxdomain, :servfail] do
    test "real DNS #{response} still records a retryable delivery failure", %{actor: actor} do
      dns = NativeDNSFixture.start(%{inet: unquote(response), inet6: unquote(response)})
      peer(dns.host)
      inbox = "https://#{dns.host}/inbox"

      assert {:error, {:error, :unresolvable_address}} =
               Publisher.publish_one(params(actor, inbox))

      assert NativeDNSFixture.requests(dns) != []
      assert_failure(dns.host)
    end
  end

  test "legacy transport timeout remains retryable without another format attempt", %{
    actor: actor
  } do
    dns = public_dns()
    inbox = "https://#{dns.host}/inbox"
    calls = adapter(fn _, _ -> {:error, :timeout} end)
    assert {:error, {:error, :timeout}} = Publisher.publish_one(params(actor, inbox))
    assert [%{modern: false}] = requests(calls)
    assert_failure(dns.host)
  end

  test "preferred RFC transport timeout neither replays the POST nor downgrades preference", %{
    actor: actor
  } do
    dns = public_dns()
    inbox = "https://#{dns.host}/inbox"
    remember(inbox)
    calls = adapter(fn _, _ -> {:error, :timeout} end)
    assert {:error, {:error, :timeout}} = Publisher.publish_one(params(actor, inbox))
    assert [%{modern: true}] = requests(calls)
    assert SignatureNegotiation.prefers_rfc9421?(inbox)
    assert_failure(dns.host)
  end

  test "legacy rejection followed by RFC timeout keeps the transport outcome retryable", %{
    actor: actor
  } do
    dns = public_dns()
    inbox = "https://#{dns.host}/inbox"

    calls =
      adapter(fn _, count ->
        if count == 1,
          do: {:ok, %Tesla.Env{status: 401, body: "signature format"}},
          else: {:error, :timeout}
      end)

    assert {:error, {:error, :timeout}} = Publisher.publish_one(params(actor, inbox))
    assert [%{modern: false}, %{modern: true}] = requests(calls)
    assert_failure(dns.host)
  end

  test "an explicit RFC authentication rejection still permits legacy compatibility", %{
    actor: actor
  } do
    dns = public_dns()
    inbox = "https://#{dns.host}/inbox"
    remember(inbox)

    calls =
      adapter(fn _, count ->
        if count == 1,
          do: {:ok, %Tesla.Env{status: 401, body: "legacy required"}},
          else: {:ok, %Tesla.Env{status: 202, body: "accepted"}}
      end)

    assert {:ok, %Tesla.Env{status: 202}} = Publisher.publish_one(params(actor, inbox))
    assert [%{modern: true}, %{modern: false}] = requests(calls)
    refute SignatureNegotiation.prefers_rfc9421?(inbox)
  end

  test "a local RFC signing failure can fall back before any POST was sent", %{actor: actor} do
    dns = public_dns()
    inbox = "https://#{dns.host}/inbox"
    remember(inbox)
    calls = adapter(fn _, _ -> {:ok, %Tesla.Env{status: 202, body: "accepted"}} end)

    with_mock Signature, [:passthrough],
      sign_rfc9421: fn _, _, _, _ -> {:error, :invalid_private_key} end do
      assert {:ok, %Tesla.Env{status: 202}} = Publisher.publish_one(params(actor, inbox))
    end

    assert [%{modern: false}] = requests(calls)
    refute SignatureNegotiation.prefers_rfc9421?(inbox)
  end

  defp params(actor, inbox) do
    id = actor.ap_id <> "/activities/transport-policy"

    %{
      inbox: inbox,
      actor: actor,
      id: id,
      json:
        Jason.encode!(%{
          "id" => id,
          "type" => "Create",
          "actor" => actor.ap_id,
          "object" => %{
            "id" => id <> "/object",
            "type" => "Note",
            "attributedTo" => actor.ap_id,
            "content" => "Isolated transport fixture"
          }
        })
    }
  end

  defp peer(host) do
    insert(:instance,
      host: host,
      metadata_updated_at: NaiveDateTime.utc_now(),
      metadata: %Instance.Pleroma.Instances.Metadata{
        software_name: "transport-fixture",
        failure_count: 0
      }
    )
  end

  defp health(host),
    do:
      Repo.query!("SELECT unreachable_since, metadata::text FROM instances WHERE host = $1", [
        host
      ]).rows

  defp assert_failure(host) do
    assert [[unreachable, metadata]] = health(host)
    assert unreachable != nil
    fields = Jason.decode!(metadata)
    assert fields["failure_count"] == 1
    assert fields["backoff_until"] != nil
  end

  defp public_dns do
    dns = NativeDNSFixture.start(%{inet: {:addresses, [{8, 8, 8, 8}]}, inet6: {:addresses, []}})
    peer(dns.host)
    dns
  end

  defp remember(inbox) do
    :ok = SignatureNegotiation.remember_rfc9421(inbox)
    assert SignatureNegotiation.prefers_rfc9421?(inbox)
    uri = URI.parse(inbox)
    key = "#{uri.scheme}://#{String.downcase(uri.host)}:#{uri.port}"
    on_exit(fn -> Cachex.del(:http_signature_format_cache, key) end)
  end

  defp adapter(response) do
    {:ok, state} = Agent.start_link(fn -> [] end)
    on_exit(fn -> if Process.alive?(state), do: Agent.stop(state) end)

    Tesla.Mock.mock(fn env ->
      count =
        Agent.get_and_update(state, fn calls ->
          assert length(calls) < 8

          modern =
            Enum.any?(env.headers, fn {name, _} ->
              String.downcase(to_string(name)) == "signature-input"
            end)

          {length(calls) + 1, calls ++ [%{method: env.method, modern: modern}]}
        end)

      response.(env, count)
    end)

    state
  end

  defp requests(state), do: Agent.get(state, & &1)
end

# end of publisher_transport_policy_test.exs
