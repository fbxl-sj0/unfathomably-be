# Unfathomably BE
# ----------------
#
# File: test/pleroma/nostr/relay_info_test.exs
#
# Purpose:
#   Protect bounded NIP-11 metadata from invalid UTF-8 truncation.
#
# Responsibilities:
#   - exercise approved relay metadata through the ordinary HTTP boundary
#   - retain complete Unicode characters within the configured byte limits
#   - keep normalized relay information safe for JSON rendering
#
# This file intentionally does NOT contact external relays or change relay policy.

defmodule Pleroma.Nostr.RelayInfoTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Nostr
  alias Pleroma.Nostr.RelayInfo

  @relay "wss://unicode-relay.example"

  setup do
    clear_config([Nostr, :external_relays], [@relay])
    clear_config([:cachex, :provider], Cachex)
    Cachex.del(:nostr_relay_info_cache, @relay)

    on_exit(fn -> Cachex.del(:nostr_relay_info_cache, @relay) end)
    :ok
  end

  test "truncates relay metadata without splitting Unicode characters" do
    document = %{
      "name" => String.duplicate("a", 255) <> <<0x20AC::utf8>>,
      "software" => String.duplicate("b", 2_047) <> <<0x1F642::utf8>>,
      "version" => String.duplicate(<<0xE9::utf8>>, 129),
      "supported_nips" => [1, 11]
    }

    mock_information(document)

    assert {:ok, information} = RelayInfo.get(@relay)
    assert information["name"] == String.duplicate("a", 255)
    assert information["software"] == String.duplicate("b", 2_047)
    assert information["version"] == String.duplicate(<<0xE9::utf8>>, 128)
    assert {:ok, _json} = Jason.encode(information)

    for {field, limit} <- [{"name", 256}, {"software", 2_048}, {"version", 256}] do
      assert String.valid?(information[field])
      assert byte_size(information[field]) <= limit
    end

    assert {:ok, ^information} = RelayInfo.get(@relay)
  end

  test "preserves complete metadata ending exactly at its byte limit" do
    document = %{
      "name" => String.duplicate(<<0xE9::utf8>>, 128),
      "software" => String.duplicate("b", 2_048),
      "version" => String.duplicate("v", 256),
      "supported_nips" => [1, 11]
    }

    mock_information(document)

    assert {:ok, information} = RelayInfo.get(@relay)

    for field <- ["name", "software", "version"] do
      assert information[field] == document[field]
    end

    assert {:ok, _json} = Jason.encode(information)
  end

  defp mock_information(document) do
    body = Jason.encode!(document)

    Tesla.Mock.mock(fn %{method: :get} ->
      %Tesla.Env{status: 200, body: body}
    end)
  end
end

# end of test/pleroma/nostr/relay_info_test.exs
