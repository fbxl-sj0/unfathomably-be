# Project: Unfathomably block synchronization protocol qualification
# File: protocol_test.exs
# Purpose: Prove exact wire summaries and asymmetric snapshot safety.
# Responsibilities: Independent vectors, strict authority and incomplete state.
# This file does not prove endpoint authentication or mutate relationships.
defmodule Pleroma.Web.ActivityPub.BlockSynchronization.ProtocolTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.ActivityPub.BlockSynchronization.Protocol

  @sender "https://a.example"
  @receiver "https://b.example"
  @alice @sender <> "/users/alice"
  @carol @sender <> "/users/carol"
  @bob @receiver <> "/users/bob"
  @zero String.duplicate("0", 64)
  @alice_digest "5a0f09e214e8951a292c01ce220e3b768e738ab28917c73a3ced82e8fd8c77c2"
  @both_digest "5267015e810867e01494e494c2cbe378fe9bf05e4e5dba51d65f38cbe4a47dd5"
  @url @sender <> "/federation/block-sync"
  @expanded "https://w3id.org/fep/070c#blockSynchronizationDigest"

  defp item(actor \\ @alice, object \\ @bob),
    do: %{"type" => "Block", "actor" => actor, "object" => object}

  defp snapshot(items, options) do
    Protocol.snapshot(items, @sender, @receiver, options)
  end

  test "matches the independent draft and SHA-256 pair vectors" do
    assert Protocol.digest([{@alice, @bob}]) == {:ok, @alice_digest}
    assert Protocol.digest([{@alice, @bob}, {@carol, @bob}]) == {:ok, @both_digest}
    assert Protocol.digest([{@carol, @bob}, {@alice, @bob}]) == {:ok, @both_digest}
    assert Protocol.digest([]) == {:ok, @zero}
  end

  test "duplicates do not cancel a set member out of its XOR summary" do
    assert Protocol.digest([{@alice, @bob}, {@alice, @bob}]) == {:ok, @alice_digest}
  end

  test "digest inputs keep exact ID spelling rather than origin normalization" do
    assert {:ok, escaped} = Protocol.digest([{@sender <> "/users/%61lice", @bob}])
    refute escaped == @alice_digest
    assert {:ok, different_case} = Protocol.digest([{"https://A.example/users/alice", @bob}])
    refute different_case == @alice_digest
    assert Protocol.same_origin?("https://A.example:443/users/alice", @sender)
  end

  test "invalid pairs are errors rather than silently changing the summary" do
    assert {:error, :invalid_pair} = Protocol.digest([{@alice, @bob}, {nil, @bob}])
    assert {:error, :invalid_pair} = Protocol.digest([%{"actor" => @alice, "object" => @bob}])
    assert {:error, :invalid_pair} = Protocol.digest([{@alice <> "\n", @bob}])
    assert {:error, :invalid_pairs} = Protocol.digest(nil)
  end

  test "header formatting and parsing agree without rewriting endpoint IDs" do
    assert {:ok, header} = Protocol.format_header(@url, @both_digest)
    assert header == ~s(url="#{@url}", digest="#{@both_digest}")
    assert {:ok, %{url: @url, digest: @both_digest}} = Protocol.parse_header(header)
  end

  test "parameter order, horizontal whitespace and extensions remain interoperable" do
    header = ~s( \tdigest = "#{String.upcase(@both_digest)}",\tversion="1", url = "#{@url}" \t)
    assert {:ok, %{url: @url, digest: @both_digest}} = Protocol.parse_header(header)
  end

  test "quoted-pair escapes are decoded before URL validation" do
    header = ~s(url="https:\\/\\/a.example/federation/block-sync", digest="#{@both_digest}")
    assert {:ok, %{url: @url}} = Protocol.parse_header(header)
  end

  for value <- [
        nil,
        false,
        7,
        %{},
        [],
        <<255>>,
        "",
        "url=\"x\"",
        "url=\"https://a.example\", digest=\"no\""
      ] do
    test "malformed header #{inspect(value)} returns an ordinary error" do
      assert {:error, :invalid_header} = Protocol.parse_header(unquote(Macro.escape(value)))
    end
  end

  test "duplicate parameters and line breaks cannot change interpretation" do
    assert {:ok, header} = Protocol.format_header(@url, @both_digest)

    for invalid <- [
          header <> ~s(, url="https://other.example/sync"),
          header <> ~s(, DIGEST="#{@zero}"),
          header <> ",",
          header <> "\n",
          String.replace(header, ", digest", ",\ndigest"),
          ~s(url="https://user@a.example/sync", digest="#{@zero}"),
          ~s(url="https://a.example:bad/sync", digest="#{@zero}"),
          ~s(url="https://a.example:65536/sync", digest="#{@zero}"),
          ~s(url="#{@url}#fragment", digest="#{@zero}")
        ] do
      assert {:error, :invalid_header} = Protocol.parse_header(invalid)
    end
  end

  test "wire fields and identifiers have explicit size limits" do
    assert {:error, :invalid_header} = Protocol.parse_header(String.duplicate("x", 2_049))
    refute Protocol.origin("https://a.example/" <> String.duplicate("x", 4_097))
    assert {:error, :invalid_header} = Protocol.format_header(@url, @both_digest <> "\n")
  end

  test "compact and expanded digests agree or fail as ambiguous" do
    assert Protocol.collection_digest(%{"blockSynchronizationDigest" => @both_digest}) ==
             {:ok, @both_digest}

    assert Protocol.collection_digest(%{@expanded => @both_digest}) == {:ok, @both_digest}

    assert Protocol.collection_digest(%{
             "blockSynchronizationDigest" => String.upcase(@both_digest),
             @expanded => @both_digest
           }) == {:ok, @both_digest}

    assert {:error, :invalid_digest} =
             Protocol.collection_digest(%{
               "blockSynchronizationDigest" => @zero,
               @expanded => @both_digest
             })

    assert {:error, :invalid_digest} = Protocol.collection_digest(%{})
    assert {:error, :invalid_digest} = Protocol.collection_digest(nil)
  end

  test "a complete snapshot still needs complete identity resolution" do
    assert {:ok, state} =
             snapshot([item(@alice), item(@carol)],
               complete: true,
               digest: @both_digest,
               total_items: 2
             )

    assert state.pairs == [{@alice, @bob}, {@carol, @bob}]
    assert Protocol.removals_allowed?(state, true)
    refute Protocol.removals_allowed?(state, false)
    refute Protocol.removals_allowed?(state, nil)
  end

  test "a complete empty snapshot is different from a failed or absent response" do
    assert {:ok, state} = snapshot([], complete: true, digest: @zero, total_items: 0)
    assert Protocol.removals_allowed?(state, true)
    assert {:error, :invalid_snapshot} = snapshot(nil, complete: true, digest: @zero)
    assert {:ok, missing_digest} = snapshot([], complete: true)
    refute Protocol.removals_allowed?(missing_digest, true)
  end

  test "partial snapshots retain valid additions but never authorize removals" do
    assert {:ok, state} = snapshot([item()], complete: false, digest: @alice_digest)
    assert state.pairs == [{@alice, @bob}]
    refute Protocol.removals_allowed?(state, true)
  end

  test "a signed hint cannot replace the fetched collection digest" do
    assert {:ok, missing} = snapshot([item()], complete: true, hint_digest: @alice_digest)
    refute Protocol.removals_allowed?(missing, true)

    assert {:ok, current} =
             snapshot([item()], complete: true, digest: @alice_digest, hint_digest: @zero)

    assert Protocol.removals_allowed?(current, true)
  end

  test "changed snapshots and inconsistent totals do not authorize removals" do
    for options <- [
          [complete: true, digest: @zero],
          [complete: true, digest: @alice_digest, total_items: 2],
          [complete: true, digest: @alice_digest, total_items: "1"],
          [complete: true, digest: @alice_digest, total_items: -1]
        ] do
      assert {:ok, state} = snapshot([item()], options)
      assert state.pairs == [{@alice, @bob}]
      refute Protocol.removals_allowed?(state, true)
    end
  end

  test "foreign authorities, malformed items and wrong activity types disable removals" do
    for invalid <- [
          item("https://other.example/users/alice"),
          item(@alice, "https://other.example/users/bob"),
          item("https://a.example:8443/users/alice"),
          item(@alice, "http://b.example/users/bob"),
          %{"type" => "Note", "actor" => @alice, "object" => @bob},
          nil
        ] do
      assert {:ok, state} = snapshot([item(), invalid], complete: true, digest: @alice_digest)
      assert state.invalid_count == 1
      assert state.pairs == [{@alice, @bob}]
      refute Protocol.removals_allowed?(state, true)
    end
  end

  test "embedded references and expanded Block types preserve their actor IDs" do
    value = %{
      "type" => ["https://www.w3.org/ns/activitystreams#Block", "https://example.test/Extension"],
      "actor" => %{"id" => @alice},
      "object" => %{"id" => @bob}
    }

    assert {:ok, state} = snapshot([value], complete: true, digest: @alice_digest)
    assert Protocol.removals_allowed?(state, true)
    assert state.pairs == [{@alice, @bob}]
  end

  test "duplicate collection entries cannot conceal a pair through XOR cancellation" do
    assert {:ok, state} =
             snapshot([item(), item()], complete: true, digest: @zero, total_items: 2)

    assert state.digest == @alice_digest
    assert state.duplicate_count == 1
    refute Protocol.removals_allowed?(state, true)
  end

  test "item budgets fail closed instead of mistaking a prefix for a complete set" do
    assert {:error, :too_many_items} = snapshot([item(), item(@carol)], max_items: 1)
    assert {:error, :invalid_snapshot} = snapshot([item()], max_items: 0)
    assert {:error, :invalid_snapshot} = snapshot([item()], max_items: 50_001)
  end

  test "authority does not come from credentials, malformed ports or local aliases" do
    for invalid <- [
          "https://user@a.example",
          "https://a.example:bad",
          "https://a.example:65536",
          "https://a.example:0",
          "https://a.example\n",
          nil,
          <<255>>
        ] do
      refute Protocol.same_origin?(invalid, @sender)
    end

    assert {:error, :invalid_snapshot} = Protocol.snapshot([], @sender, @sender, [])
  end
end

# end of protocol_test.exs
