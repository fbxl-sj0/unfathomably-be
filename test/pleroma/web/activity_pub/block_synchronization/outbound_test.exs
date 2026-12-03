# Project: Unfathomably block synchronization qualification
# File: outbound_test.exs
# Purpose: Exercise cached SQL hints and real publisher signature bytes.
# Responsibilities: Disclosure scope, policy revocation and both wire formats.
# This file does not send production activities or prove a stock peer exchange.
defmodule Pleroma.Web.ActivityPub.BlockSynchronization.OutboundTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.HTTP.MessageSignatures
  alias Pleroma.HTTP.RemoteDocument
  alias Pleroma.HTTP.SignatureNegotiation
  alias Pleroma.Instances.Instance
  alias Pleroma.Repo
  alias Pleroma.UserRelationship
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Disclosure
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Outbound
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Policy
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Protocol
  alias Pleroma.Web.ActivityPub.FollowersSynchronization
  alias Pleroma.Web.ActivityPub.Publisher
  alias Pleroma.Web.Endpoint

  import Ecto.Query
  import Mock
  import Pleroma.Factory

  @cache :block_synchronization_hint_cache
  @peer "https://wire-block.example"
  @inbox @peer <> "/inbox?via=fixture"
  @followers ~s(collectionId="https://local.example/followers", digest="fixture")

  setup do
    clear_config([:instance, :federating], true)
    clear_config([:mrf_simple, :reject], [])
    clear_config([:mrf_simple, :accept], [])
    clear_config([:instance, :quarantined_instances], [])
    clear_config([:activitypub, :sign_query_part], true)
    configure()
    Cachex.clear(@cache)
    SignatureNegotiation.forget(@inbox)
    on_exit(fn -> SignatureNegotiation.forget(@inbox) end)

    actor = insert(:user)
    target = remote(@peer)
    insert(:user_relationship, source: actor, target: target)

    insert(:instance,
      host: "wire-block.example",
      metadata_updated_at: NaiveDateTime.utc_now(),
      metadata: %Instance.Pleroma.Instances.Metadata{software_name: "block-fixture"}
    )

    %{actor: actor, target: target}
  end

  defp configure(overrides \\ []) do
    clear_config(
      Policy,
      Keyword.merge(
        [enabled: true, disclose: true, managed_origin: Endpoint.url(), peer_allowlist: [@peer]],
        overrides
      )
    )
  end

  defp remote(origin),
    do:
      insert(:user,
        local: false,
        ap_id: origin <> "/users/target#{System.unique_integer([:positive])}"
      )

  defp parsed_hint(actor, inbox \\ @inbox, json \\ nil) do
    value = Outbound.outbound_header(actor, inbox, json)
    assert is_binary(value)
    assert {:ok, hint} = Protocol.parse_header(value)
    hint
  end

  test "default-off disclosure does not prepare a hint", %{actor: actor} do
    configure(enabled: false)
    assert Outbound.outbound_header(actor, @inbox) == nil
    assert Cachex.size(@cache) == {:ok, 0}
  end

  test "remote and wrongly managed signing identities cannot disclose", %{
    actor: actor,
    target: target
  } do
    assert Outbound.outbound_header(target, @inbox) == nil

    assert Outbound.outbound_header(%{actor | ap_id: @peer <> "/users/false-local"}, @inbox) ==
             nil

    assert Cachex.size(@cache) == {:ok, 0}
  end

  test "repeated ordinary deliveries share a bounded digest hint", context do
    counter = start_supervised!({Agent, fn -> 0 end})

    with_mock Disclosure, [:passthrough],
      fetch: fn peer ->
        Agent.update(counter, &(&1 + 1))
        :meck.passthrough([peer])
      end do
      first = parsed_hint(context.actor)
      for _ <- 1..5, do: assert(parsed_hint(context.actor) == first)
      assert Agent.get(counter, & &1) == 1
      assert {:ok, [key]} = Cachex.keys(@cache)
      assert {:ok, ttl} = Cachex.ttl(@cache, key)
      assert ttl > 0 and ttl <= 60_000
    end
  end

  test "policy revocation takes effect on a warm cache", %{actor: actor} do
    parsed_hint(actor)
    configure(disclose: false)
    assert Outbound.outbound_header(actor, @inbox) == nil
    configure()
    clear_config([:instance, :quarantined_instances], [{"wire-block.example", "paused"}])
    assert Outbound.outbound_header(actor, @inbox) == nil
  end

  test "hints use only the destination's local block set, never imported blocks", context do
    configure(peer_allowlist: ["*"])
    other = remote("https://other-block.example")
    insert(:user_relationship, source: context.actor, target: other)
    insert(:user_relationship, source: other, target: context.target)
    assert {:ok, expected} = Protocol.digest([{context.actor.ap_id, context.target.ap_id}])
    assert parsed_hint(context.actor).digest == expected
    assert {:ok, other_expected} = Protocol.digest([{context.actor.ap_id, other.ap_id}])

    assert parsed_hint(context.actor, "https://other-block.example/inbox").digest ==
             other_expected

    assert {:ok, document} = Disclosure.fetch(@peer)
    assert parsed_hint(context.actor).digest == document["blockSynchronizationDigest"]
  end

  test "unavailable hint cache omits the optional field", %{actor: actor} do
    with_mock Cachex, [:passthrough],
      fetch: fn @cache, _key, _fallback -> {:error, :no_cache} end do
      assert Outbound.outbound_header(actor, @inbox) == nil
    end
  end

  test "over-budget snapshots are negatively cached instead of queried per POST", %{actor: actor} do
    counter = start_supervised!({Agent, fn -> 0 end})

    with_mock Disclosure, [:passthrough],
      fetch: fn _peer ->
        Agent.update(counter, &(&1 + 1))
        {:error, :too_many_items}
      end do
      for _ <- 1..5, do: assert(Outbound.outbound_header(actor, @inbox) == nil)
      assert Agent.get(counter, & &1) == 1
    end
  end

  test "a full hint cache cannot admit another peer or trigger another SQL query", %{actor: actor} do
    for key <- 1..1_000,
        do: Cachex.put(@cache, {:capacity_fixture, key}, :unavailable, ttl: 60_000)

    with_mock Disclosure, [:passthrough],
      fetch: fn _peer -> flunk("Snapshot queried past capacity") end do
      assert Outbound.outbound_header(actor, @inbox) == nil
      assert Cachex.size(@cache) == {:ok, 1_000}
    end
  end

  test "a competing cold peer never waits behind another snapshot query", %{actor: actor} do
    configure(peer_allowlist: ["*"])
    parent = self()

    with_mock Disclosure, [:passthrough],
      fetch: fn _peer ->
        send(parent, {:snapshot_loading, self()})

        receive do
          :finish_snapshot -> :ok
        after
          5_000 -> :ok
        end

        {:ok,
         %{
           "id" => Endpoint.url() <> "/federation/block-sync",
           "blockSynchronizationDigest" => String.duplicate("0", 64)
         }}
      end do
      task = Task.async(fn -> Outbound.outbound_header(actor, @inbox) end)
      assert_receive {:snapshot_loading, courier}, 5_000
      assert Outbound.outbound_header(actor, "https://other-cold-peer.example/inbox") == nil
      send(courier, :finish_snapshot)
      assert is_binary(Task.await(task, 5_000))
    end
  end

  test "Block and Undo Block refresh a cached hint immediately", context do
    original = parsed_hint(context.actor)
    added = remote(@peer)
    insert(:user_relationship, source: context.actor, target: added)
    assert parsed_hint(context.actor, @inbox, Jason.encode!(%{"type" => "Create"})) == original
    block = Jason.encode!(%{"type" => "Block"})
    changed = parsed_hint(context.actor, @inbox, block)
    refute changed.digest == original.digest

    Repo.delete_all(
      from(row in UserRelationship,
        where: row.source_id == ^context.actor.id and row.target_id == ^added.id
      )
    )

    undo = Jason.encode!(%{"type" => "Undo", "object" => %{"type" => "Block"}})
    assert parsed_hint(context.actor, @inbox, undo).digest == original.digest
  end

  test "nondefault ports cannot share the default port cache entry", context do
    configure(peer_allowlist: ["*"])
    target = remote(@peer <> ":8443")
    insert(:user_relationship, source: context.actor, target: target)
    regular = parsed_hint(context.actor)
    other = parsed_hint(context.actor, @peer <> ":8443/inbox")
    refute regular.digest == other.digest
    assert {:ok, expected} = Protocol.digest([{context.actor.ap_id, target.ap_id}])
    assert other.digest == expected
  end

  for format <- [:legacy, :rfc9421] do
    @tag wire_format: format
    test "#{format} publisher signs both synchronization fields",
         %{wire_format: format} = context do
      if format == :rfc9421, do: SignatureNegotiation.remember_rfc9421(@inbox)

      publish(context.actor, fn _, _, _ -> 202 end)
      assert_receive {:wire, inbox, json, headers}
      values = normalized(headers)
      assert values["collection-synchronization"] == @followers
      assert {:ok, hint} = Protocol.parse_header(values["block-synchronization"])
      assert hint == parsed_hint(context.actor)
      assert valid_wire?(context.actor, inbox, json, headers)

      refute valid_wire?(context.actor, inbox, json, [
               {"Block-Synchronization", "tampered"}
               | List.keydelete(headers, "Block-Synchronization", 0)
             ])

      refute valid_wire?(context.actor, inbox, json, [
               {"Collection-Synchronization", "tampered"}
               | List.keydelete(headers, "Collection-Synchronization", 0)
             ])
    end
  end

  for first <- [:legacy, :rfc9421] do
    @tag first_format: first
    test "#{first} signature fallback preserves both signed fields", %{
      actor: actor,
      first_format: first
    } do
      if first == :rfc9421, do: SignatureNegotiation.remember_rfc9421(@inbox)

      publish(actor, fn _, _, headers ->
        modern = Map.has_key?(normalized(headers), "signature-input")
        if modern == (first == :rfc9421), do: 401, else: 202
      end)

      for _ <- 1..2 do
        assert_receive {:wire, inbox, json, headers}
        assert normalized(headers)["collection-synchronization"] == @followers
        assert is_binary(normalized(headers)["block-synchronization"])
        assert valid_wire?(actor, inbox, json, headers)
      end
    end
  end

  test "disabled block disclosure leaves follower hints and delivery intact", %{actor: actor} do
    configure(enabled: false)
    publish(actor, fn _, _, _ -> 202 end)
    assert_receive {:wire, inbox, json, headers}
    assert normalized(headers)["block-synchronization"] == nil
    assert normalized(headers)["collection-synchronization"] == @followers
    assert valid_wire?(actor, inbox, json, headers)
  end

  test "snapshot failure does not cancel ordinary delivery", %{actor: actor} do
    with_mock Disclosure, [:passthrough], fetch: fn _peer -> {:error, :too_many_items} end do
      publish(actor, fn _, _, _ -> 202 end)
    end

    assert_receive {:wire, inbox, json, headers}
    assert normalized(headers)["block-synchronization"] == nil
    assert valid_wire?(actor, inbox, json, headers)
  end

  defp publish(actor, response) do
    params = %{
      actor: actor,
      inbox: @inbox,
      id: actor.ap_id <> "/activities/block-wire",
      json:
        Jason.encode!(%{
          "id" => actor.ap_id <> "/activities/block-wire",
          "type" => "Create",
          "actor" => actor.ap_id,
          "object" => %{
            "id" => actor.ap_id <> "/objects/block-wire",
            "type" => "Note",
            "attributedTo" => actor.ap_id,
            "content" => "Private wire fixture"
          }
        })
    }

    with_mocks [
      {FollowersSynchronization, [:passthrough], [outbound_header: fn _, _ -> @followers end]},
      {RemoteDocument, [:passthrough],
       [
         post: fn inbox, json, headers, _options ->
           send(self(), {:wire, inbox, json, headers})

           {:ok,
            %Tesla.Env{status: response.(inbox, json, headers), body: "fixture", headers: []}}
         end
       ]}
    ] do
      assert {:ok, %Tesla.Env{status: 202}} = Publisher.publish_one(params)
    end
  end

  defp normalized(headers),
    do: Map.new(headers, fn {name, value} -> {String.downcase(to_string(name)), value} end)

  # Independently verify the actual signature bytes rather than mocking a
  # verifier or trusting that a field appeared in the outgoing header list.
  # Host and Content-Length are filled by the HTTP transport from URL/body.
  defp valid_wire?(actor, inbox, json, headers) do
    [entry] = :public_key.pem_decode(actor.keys)

    {:RSAPrivateKey, _, modulus, exponent, _, _, _, _, _, _, _} =
      :public_key.pem_entry_decode(entry)

    public = {:RSAPublicKey, modulus, exponent}
    uri = URI.parse(inbox)

    host =
      if uri.port == URI.default_port(uri.scheme),
        do: uri.host,
        else: uri.host <> ":" <> Integer.to_string(uri.port)

    values =
      normalized(headers)
      |> Map.put("host", host)
      |> Map.put("content-length", to_string(byte_size(json)))

    conn = Plug.Test.conn("POST", inbox, json)
    conn = %{conn | req_headers: Map.to_list(values)}

    if Map.has_key?(values, "signature-input") do
      {:ok, components} = MessageSignatures.selected_components(conn)
      "sig1=" <> parameters = values["signature-input"]
      "sig1=:" <> encoded = values["signature"]
      signature = encoded |> String.trim_trailing(":") |> Base.decode64!()

      base =
        Enum.map(components, fn component ->
          value =
            case component do
              "@method" -> "POST"
              "@target-uri" -> inbox
              field -> Map.fetch!(values, field)
            end

          ~s("#{component}": #{value})
        end) ++ [~s("@signature-params": #{parameters})]

      values["content-digest"] == MessageSignatures.content_digest(json) and
        :public_key.verify(Enum.join(base, "\n"), :sha256, signature, public)
    else
      parsed = HTTPSignatures.signature_for_conn(conn)

      fields =
        if is_list(parsed["headers"]),
          do: parsed["headers"],
          else: String.split(parsed["headers"], " ")

      target = (uri.path || "/") <> if(is_binary(uri.query), do: "?" <> uri.query, else: "")
      values = Map.put(values, "(request-target)", "post " <> target)
      base = Enum.map_join(fields, "\n", &(&1 <> ": " <> Map.fetch!(values, &1)))
      signature = Base.decode64!(parsed["signature"])

      values["digest"] == "SHA-256=" <> Base.encode64(:crypto.hash(:sha256, json)) and
        :public_key.verify(base, :sha256, signature, public)
    end
  end
end

# end of outbound_test.exs
