# Project: Unfathomably ActivityPub validation
# File: object_id_wire_boundary_test.exs
# Purpose: Exercise canonical identifier text and authority boundaries.
# Responsibilities: Reject malformed wire IDs and preserve valid IDs byte-for-byte.
# Does not fetch remote URLs or substitute for native storage/index budget tests.

defmodule Pleroma.EctoType.ActivityPub.ObjectValidators.ObjectIDWireBoundaryTest do
  use ExUnit.Case, async: true

  alias Pleroma.EctoType.ActivityPub.ObjectValidators.ObjectID

  @valid_ids [
    {"query and fragment", "https://example.org/objects/one?x=%20#key"},
    {"non-default port", "https://example.org:8443/objects/one"},
    {"IPv6 authority", "https://[2001:db8::1]/objects/one"},
    {"Unicode path", "https://example.org/books/\u00E9dition"},
    {"encoded control octets", "https://example.org/objects/%00%0A%FF"},
    {"encoded literal at sign", "https://example.org/objects/a%40b"},
    {"long opaque path", "https://example.org/objects/" <> String.duplicate("a", 4_096)}
  ]

  for {label, id} <- @valid_ids do
    test "preserves valid #{label}" do
      id = unquote(id)
      assert ObjectID.cast(id) == {:ok, id}
      assert ObjectID.cast(%{"id" => id}) == {:ok, id}
    end
  end

  @invalid_ids [
    {"username", "https://user@example.org/objects/one"},
    {"password", "https://user:password@example.org/objects/one"},
    {"empty credentials", "https://@example.org/objects/one"},
    {"literal space", "https://example.org/objects/one two"},
    {"leading whitespace", " https://example.org/objects/one"},
    {"trailing whitespace", "https://example.org/objects/one "},
    {"embedded tab", "https://example.org/objects/one\t"},
    {"embedded newline", "https://example.org/objects/one\n"},
    {"embedded carriage return", "https://example.org/objects/one\r"},
    {"NUL", "https://example.org/objects/one" <> <<0>>},
    {"DEL", "https://example.org/objects/one" <> <<127>>},
    {"invalid UTF-8", "https://example.org/objects/one" <> <<255>>},
    {"zero port", "https://example.org:0/objects/one"},
    {"out-of-range port", "https://example.org:65536/objects/one"},
    {"malformed port", "https://example.org:abc/objects/one"}
  ]

  for {label, id} <- @invalid_ids do
    test "rejects #{label} without altering a nested identifier" do
      id = unquote(id)
      assert ObjectID.cast(id) == :error
      assert ObjectID.cast(%{"id" => id}) == :error
    end
  end

  test "non-binary and malformed nested inputs remain errors" do
    for id <- [nil, 12, :invalid, %{}, %{"id" => nil}, %{"id" => %{}}] do
      assert ObjectID.cast(id) == :error
    end
  end
end

# end of object_id_wire_boundary_test.exs
