# Unfathomably BE - dns_resolution_budget_test.exs
# Purpose: Exercise the real resolver and HTTP address guard with owned DNS wire data.
# Responsibilities: dual-stack admission, incomplete answers and total deadlines.
# Does not mock inet.getaddrs, contact public DNS or publish social activities.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.HTTP.DNSResolutionBudgetTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.HTTP
  alias Pleroma.HTTP.DNSResolver
  alias Pleroma.HTTP.PublicAddress
  alias Pleroma.HTTP.ResolverBackend
  alias Pleroma.NativeDNSFixture, as: DNSFixture

  @public_ipv4 {8, 8, 8, 8}
  @public_ipv6 {0x2001, 0x4860, 0x4860, 0, 0, 0, 0, 0x8888}
  @private_ipv6 {0xFD00, 0, 0, 0, 0, 0, 0, 1}

  setup do
    # The normal test hostname bypass would avoid DNS entirely. Only this
    # serialized, loopback-backed suite uses production address validation.
    clear_config(:env, :prod)
    clear_config([:http, :private_address_allowlist], [])
    clear_config([:http, :dns_timeout], 500)
    :ok
  end

  test "owned DNS fixture restores every captured resolver option" do
    original = DNSFixture.snapshot_options()
    fixture = DNSFixture.start(%{inet: {:addresses, [@public_ipv4]}})
    assert {:ok, @public_ipv4} = PublicAddress.resolve_public_address(fixture.host)
    DNSFixture.restore(original)
    assert DNSFixture.snapshot_options() == original
  end

  test "resolver file reload cannot replace captured empty nameservers" do
    original = DNSFixture.snapshot_options()
    on_exit(fn -> DNSFixture.restore(original) end)
    DNSFixture.start()
    captured = Keyword.put(original, :nameservers, [])
    DNSFixture.restore(captured)
    assert Map.new(DNSFixture.snapshot_options()) == Map.new(captured)
  end

  test "configured hosts-file resolution remains available without DNS" do
    fixture = DNSFixture.start()
    :ok = :inet_db.res_option(:lookup, [:file])
    assert {:ok, addresses} = DNSResolver.resolve("localhost", 500)
    assert {127, 0, 0, 1} in addresses
    assert DNSFixture.requests(fixture) == []
  end

  test "configured native resolution retains operating-system hosts entries" do
    fixture = DNSFixture.start()
    :ok = :inet_db.res_option(:lookup, [:native])
    assert {:ok, addresses} = ResolverBackend.lookup(~c"localhost", :inet, [:native])
    assert {127, 0, 0, 1} in addresses
    assert DNSFixture.requests(fixture) == []
  end

  test "a missing hosts-file entry can fall through to configured DNS" do
    fixture = DNSFixture.start(%{inet: {:addresses, [@public_ipv4]}})
    :ok = :inet_db.res_option(:lookup, [:file, :dns])
    assert {:ok, @public_ipv4} = PublicAddress.resolve_public_address(fixture.host)
    assert families(fixture) == [:inet, :inet6]
  end

  test "the DNS backend preserves SERVFAIL rather than returning NXDOMAIN" do
    fixture = DNSFixture.start(%{inet: :servfail})

    assert {:error, :servfail} =
             ResolverBackend.lookup(String.to_charlist(fixture.host), :inet, [:dns])
  end

  test "exact NXDOMAIN confirmation uses the earlier authority expiry" do
    fixture = DNSFixture.start(%{inet: {:nxdomain_soa, "example", 300, 60}})
    name = String.to_charlist(fixture.host)
    assert {:ok, 60} = ResolverBackend.confirmed_negative_ttl(name, 100)

    :ok = DNSFixture.replace_responses(fixture, %{inet: {:nxdomain_soa, "example", 3, 600}})
    assert {:ok, 3} = ResolverBackend.confirmed_negative_ttl(name, 100)
    assert families(fixture) == [:inet, :inet]
  end

  test "negative confirmation requires an enclosing authority and preserves zero TTL" do
    fixture = DNSFixture.start(%{inet: {:nxdomain_soa, "unrelated.example", 300, 300}})
    name = String.to_charlist(fixture.host)
    assert :unconfirmed = ResolverBackend.confirmed_negative_ttl(name, 100)

    :ok = DNSFixture.replace_responses(fixture, %{inet: {:nxdomain_soa, "example", 0, 600}})
    assert {:ok, 0} = ResolverBackend.confirmed_negative_ttl(name, 100)

    :ok = DNSFixture.replace_responses(fixture, %{inet: :servfail})
    assert :unconfirmed = ResolverBackend.confirmed_negative_ttl(name, 100)
  end

  test "HTTP host resolution does not substitute configured search-domain aliases" do
    fixture = DNSFixture.start(%{inet: {:addresses, [@public_ipv4]}})
    :ok = :inet_db.res_option(:domain, ~c"fbxl.net")
    :ok = :inet_db.res_option(:search, [~c"fbxl.net"])
    assert {:ok, @public_ipv4} = PublicAddress.resolve_public_address(fixture.host)
    assert families(fixture) == [:inet, :inet6]
  end

  if System.get_env("UF_NATIVE_DNS_SEARCH_TEST") == "1" do
    test "public native lookups reject a successful resolver search alias" do
      # The isolated container points libc at this fixture on UDP 53.
      # Only the fully expanded alias exists in the owned DNS zone.
      assert File.read!("/etc/resolv.conf") ==
               "nameserver 127.0.0.1\nsearch fixture.example\noptions ndots:1 timeout:1 attempts:1\n"

      host = "absent.peer.example"
      alias_host = host <> ".fixture.example"

      fixture =
        DNSFixture.start(%{inet: {:addresses, [@public_ipv4]}},
          host: alias_host,
          port: 53
        )

      :ok = :inet_db.res_option(:lookup, [:native])

      assert {:ok, [@public_ipv4]} =
               ResolverBackend.lookup(String.to_charlist(host), :inet, [:native])

      prior_requests = DNSFixture.requests(fixture)
      assert Enum.any?(prior_requests, &(&1.host == alias_host))

      assert {:error, :unresolvable_address} = PublicAddress.resolve_public_address(host)

      new_requests = Enum.drop(DNSFixture.requests(fixture), length(prior_requests))
      assert new_requests != []
      assert Enum.all?(new_requests, &(&1.host == host))
      assert {:ok, @public_ipv4} = PublicAddress.resolve_public_address(alias_host)

      clear_config([:http, :private_address_allowlist], [host])
      assert {:ok, @public_ipv4} = PublicAddress.resolve_public_address(host)
    end
  end

  test "a normal absent AAAA record retains an IPv4-only peer" do
    fixture = DNSFixture.start(%{inet: {:addresses, [@public_ipv4]}})
    assert {:ok, @public_ipv4} = PublicAddress.resolve_public_address(fixture.host)
    assert families(fixture) == [:inet, :inet6]
  end

  test "a normal absent A record retains an IPv6-only peer" do
    fixture = DNSFixture.start(%{inet6: {:addresses, [@public_ipv6]}})
    assert {:ok, @public_ipv6} = PublicAddress.resolve_public_address(fixture.host, :inet6)
    assert families(fixture) == [:inet, :inet6]
  end

  test "dual-stack peers retain explicit family selection" do
    fixture =
      DNSFixture.start(%{
        inet: {:addresses, [@public_ipv4]},
        inet6: {:addresses, [@public_ipv6]}
      })

    assert {:ok, @public_ipv6} = PublicAddress.resolve_public_address(fixture.host, :inet6)
    assert families(fixture) == [:inet, :inet6]
  end

  test "a private AAAA answer cannot hide behind a public A answer" do
    fixture =
      DNSFixture.start(%{
        inet: {:addresses, [@public_ipv4]},
        inet6: {:addresses, [@private_ipv6]}
      })

    assert {:error, :private_network_address} =
             PublicAddress.resolve_public_address(fixture.host, :inet)

    assert families(fixture) == [:inet, :inet6]
  end

  test "a private A answer cannot hide behind a public AAAA answer" do
    fixture =
      DNSFixture.start(%{
        inet: {:addresses, [{127, 0, 0, 1}]},
        inet6: {:addresses, [@public_ipv6]}
      })

    assert {:error, :private_network_address} =
             PublicAddress.resolve_public_address(fixture.host, :inet6)
  end

  test "an AAAA timeout cannot be discarded while accepting a public A answer" do
    fixture = DNSFixture.start(%{inet: {:addresses, [@public_ipv4]}, inet6: :drop})
    clear_config([:http, :dns_timeout], 70)

    assert {:error, :unresolvable_address} = PublicAddress.resolve_public_address(fixture.host)
    assert families(fixture) == [:inet, :inet6]
  end

  test "an A timeout cannot be discarded while accepting a public AAAA answer" do
    fixture = DNSFixture.start(%{inet: :drop, inet6: {:addresses, [@public_ipv6]}})
    clear_config([:http, :dns_timeout], 70)

    assert {:error, :unresolvable_address} = PublicAddress.resolve_public_address(fixture.host)
    assert families(fixture) == [:inet]
  end

  test "temporary AAAA failure is not proof that only IPv4 exists" do
    fixture = DNSFixture.start(%{inet: {:addresses, [@public_ipv4]}, inet6: :servfail})
    assert {:error, :unresolvable_address} = PublicAddress.resolve_public_address(fixture.host)
    assert Enum.uniq(families(fixture)) == [:inet, :inet6]
  end

  test "temporary A failure is not proof that only IPv6 exists" do
    fixture = DNSFixture.start(%{inet: :servfail, inet6: {:addresses, [@public_ipv6]}})
    assert {:error, :unresolvable_address} = PublicAddress.resolve_public_address(fixture.host)
    assert Enum.uniq(families(fixture)) == [:inet]
  end

  test "both DNS families share one total caller deadline" do
    fixture =
      DNSFixture.start(%{
        inet: {:delay, 100, {:addresses, [@public_ipv4]}},
        inet6: {:delay, 100, {:addresses, [@public_ipv6]}}
      })

    clear_config([:http, :dns_timeout], 150)
    started = System.monotonic_time(:millisecond)
    assert {:error, :unresolvable_address} = PublicAddress.resolve_public_address(fixture.host)
    assert System.monotonic_time(:millisecond) - started < 350
    assert families(fixture) == [:inet, :inet6]
  end

  test "an unanswered first family returns within the configured deadline" do
    fixture = DNSFixture.start(%{inet: :drop, inet6: :drop})
    clear_config([:http, :dns_timeout], 40)
    started = System.monotonic_time(:millisecond)

    assert {:error, :unresolvable_address} = PublicAddress.resolve_public_address(fixture.host)
    assert System.monotonic_time(:millisecond) - started < 150
    assert families(fixture) == [:inet]
  end

  test "DNS failures remain distinct from prohibited private addresses" do
    fixture = DNSFixture.start()

    assert {:error, :unresolvable_address} =
             PublicAddress.check_public_url("https://#{fixture.host}/key")

    assert {:error, :private_network_address} =
             PublicAddress.check_public_url("http://127.0.0.1/key")

    assert families(fixture) == [:inet, :inet6]
  end

  test "complete absence is reused across paths until the host cache expires" do
    fixture = DNSFixture.start()
    actor = "https://#{fixture.host}/actor"
    key = "https://#{String.upcase(fixture.host)}/actor/key"

    assert {:error, :unresolvable_address} = PublicAddress.check_public_url(actor)
    assert families(fixture) == [:inet, :inet6]

    assert {:error, :unresolvable_address} = PublicAddress.check_public_url(key)
    assert families(fixture) == [:inet, :inet6]
    assert {:ok, ttl} = Cachex.ttl(:dns_negative_cache, fixture.host)
    assert ttl in 1..30_000

    assert {:ok, true} = Cachex.expire(:dns_negative_cache, fixture.host, -1)
    :ok = DNSFixture.replace_responses(fixture, %{inet: {:addresses, [@public_ipv4]}})
    assert :ok = PublicAddress.check_public_url(actor)
    assert families(fixture) == [:inet, :inet6, :inet, :inet6]
  end

  test "a resolver failure leaves the next lookup free to recover" do
    fixture = DNSFixture.start(%{inet: :servfail})
    url = "https://#{fixture.host}/actor"

    assert {:error, :unresolvable_address} = PublicAddress.check_public_url(url)
    assert {:ok, nil} = Cachex.get(:dns_negative_cache, fixture.host)

    :ok = DNSFixture.replace_responses(fixture, %{inet: {:addresses, [@public_ipv4]}})
    assert :ok = PublicAddress.check_public_url(url)
  end

  test "invalid timeout configuration does not disable valid DNS resolution" do
    fixture = DNSFixture.start(%{inet: {:addresses, [@public_ipv4]}})
    clear_config([:http, :dns_timeout], :infinity)
    assert :ok = PublicAddress.check_public_url("https://#{fixture.host}/key")
  end

  test "literal public addresses need no DNS lookup" do
    fixture = DNSFixture.start()
    assert :ok = PublicAddress.check_public_url("https://8.8.8.8/key")
    assert DNSFixture.requests(fixture) == []
  end

  test "private literal addresses need no DNS lookup before rejection" do
    fixture = DNSFixture.start()

    assert {:error, :private_network_address} =
             PublicAddress.check_public_url("http://10.0.0.1/key")

    assert DNSFixture.requests(fixture) == []
  end

  test "missing requested family remains a family error not a private-address error" do
    fixture = DNSFixture.start(%{inet: {:addresses, [@public_ipv4]}})

    assert {:error, :address_family_unavailable} =
             PublicAddress.resolve_public_address(fixture.host, :inet6)
  end

  test "HTTP admission never invokes its adapter after incomplete DNS validation" do
    fixture = DNSFixture.start(%{inet: {:addresses, [@public_ipv4]}, inet6: :drop})
    clear_config([:http, :dns_timeout], 70)
    owner = self()

    Tesla.Mock.mock(fn env ->
      send(owner, {:unexpected_http, env.url})
      %Tesla.Env{status: 200, body: "{}", headers: [{"content-type", "application/json"}]}
    end)

    assert {:error, :unresolvable_address} = HTTP.get("https://#{fixture.host}/actor")
    refute_receive {:unexpected_http, _}, 20
    assert families(fixture) == [:inet, :inet6]
  end

  test "an incomplete redirect target is rejected before its adapter request" do
    fixture = DNSFixture.start(%{inet: {:addresses, [@public_ipv4]}, inet6: :drop})
    clear_config([:http, :dns_timeout], 70)
    owner = self()
    target = "https://#{fixture.host}/actor"

    Tesla.Mock.mock(fn
      %{url: "https://8.8.8.8/start"} ->
        %Tesla.Env{status: 302, headers: [{"location", target}]}

      env ->
        send(owner, {:unexpected_http, env.url})
        %Tesla.Env{status: 200, body: "{}"}
    end)

    assert {:error, :unresolvable_address} = HTTP.get("https://8.8.8.8/start")
    refute_receive {:unexpected_http, _}, 20
    assert families(fixture) == [:inet, :inet6]
  end

  defp families(fixture) do
    requests = DNSFixture.requests(fixture)
    assert Enum.all?(requests, &(&1.host == fixture.host))
    Enum.map(requests, & &1.family)
  end
end

# end of dns_resolution_budget_test.exs
