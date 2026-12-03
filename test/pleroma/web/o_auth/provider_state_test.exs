# Unfathomably provider_state_test.exs
# Tests bounded native OAuth context, not external identity or HTTP transport.
defmodule Pleroma.Web.OAuth.ProviderStateTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.OAuth.ProviderState

  test "preparation preserves opaque client state without interpreting it" do
    attributes = %{
      "client_id" => "app",
      "redirect_uri" => "https://client.example/callback",
      "scope" => "read write",
      "state" => ~s({"redirect_uri":"opaque"}),
      "prompt" => "login"
    }

    assert {:ok, prepared} = ProviderState.prepare(attributes)
    assert prepared["prompt"] == "login"
    refute Map.has_key?(prepared, "client_id")
    assert {:ok, context} = ProviderState.request_context(prepared)
    assert context["state"] == attributes["state"]
    assert context["scope"] == "read write"
    refute Map.has_key?(context, "prompt")

    assert {:ok, restored} =
             ProviderState.callback_parameters(%{"state" => "provider-nonce"}, context)

    assert restored["state"] == attributes["state"]
    assert restored["redirect_uri"] == attributes["redirect_uri"]
  end

  test "an absent native state does not become the JSON envelope" do
    assert {:ok, prepared} =
             ProviderState.prepare(%{
               "client_id" => "app",
               "redirect_uri" => "https://client.example"
             })

    assert {:ok, context} = ProviderState.request_context(prepared)
    refute Map.has_key?(context, "state")
  end

  test "legacy context expands only recognized keys" do
    state =
      Jason.encode!(%{
        "client_id" => "app",
        "redirect_uri" => "https://client.example",
        "admin" => true
      })

    assert {:ok, context} = ProviderState.decode(%{"state" => state})
    assert context["client_id"] == "app"
    refute Map.has_key?(context, "admin")
  end

  test "a provider-only request has no native client context" do
    assert :none == ProviderState.request_context(%{})
    assert :none == ProviderState.request_context(%{"state" => "random-nonce"})
  end

  for {label, value} <- [
        {"list", []},
        {"map", %{}},
        {"number", 1},
        {"boolean", true},
        {"invalid utf8", <<255>>},
        {"oversized", String.duplicate("s", 16_385)}
      ] do
    @invalid value
    test "rejects #{label} state without calling a decoder on it" do
      assert {:error, :invalid_provider_state} = ProviderState.decode(%{"state" => @invalid})
    end
  end

  for {label, attributes} <- [
        {"client array", %{"client_id" => []}},
        {"redirect map", %{"redirect_uri" => %{}}},
        {"redirect controls", %{"redirect_uri" => "https://client.example/\n"}},
        {"scope map", %{"scope" => %{}}},
        {"nested scope", %{"scopes" => [["read"]]}},
        {"many scopes", %{"scopes" => List.duplicate("read", 65)}},
        {"large cookie", %{"client_id" => "app", "state" => String.duplicate("a", 2_048)}},
        {"nonscalar provider extra", %{"prompt" => []}}
      ] do
    @attributes attributes
    test "rejects #{label} during preparation" do
      assert {:error, :invalid_provider_state} = ProviderState.prepare(@attributes)
    end
  end

  test "trusted context overrides wire client identifiers but not opaque state content" do
    context = %{
      "client_id" => "trusted",
      "redirect_uri" => "https://client.example",
      "state" => ~s({"client_id":"not-a-client"})
    }

    assert {:ok, result} =
             ProviderState.callback_parameters(
               %{"client_id" => "wire", "state" => "nonce"},
               context
             )

    assert result == context
  end
end

# end of provider_state_test.exs
