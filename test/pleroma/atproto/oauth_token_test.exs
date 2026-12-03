# Unfathomably BE
# File: test/pleroma/atproto/oauth_token_test.exs
# Exercise typed, bounded OAuth claims and DID/scope binding without wire I/O.
# Does not create sessions, publish records, persist credentials or weaken DPoP.

defmodule Pleroma.ATProto.OAuthTokenTest do
  use ExUnit.Case, async: true

  alias Pleroma.ATProto.OAuth.Token

  @did "did:plc:abcdefghijklmnopqrstuvwx"
  @scope "atproto repo:app.bsky.feed.post"

  test "valid mixed-case DPoP responses preserve the opaque token values" do
    for type <- ["DPoP", "dpop", "DPOP"] do
      assert :ok == Token.validate(Map.put(token(), "token_type", type), @scope, @did)
    end
  end

  test "tokens at the encrypted-store boundary remain accepted" do
    for size <- [1, 16_384] do
      values = %{
        "access_token" => String.duplicate("a", size),
        "refresh_token" => String.duplicate("r", size)
      }

      assert :ok == Token.validate(Map.merge(token(), values), @scope, @did)
    end
  end

  for {label, type} <- [
        {"nil", nil},
        {"empty", ""},
        {"map", %{}},
        {"list", ["DPoP"]},
        {"number", 4},
        {"boolean", true},
        {"bearer", "Bearer"},
        {"padded", "DPoP "},
        {"NUL", <<0, 100, 111, 112>>},
        {"invalid UTF-8", <<255, 100, 111, 112>>}
      ] do
    test "rejects #{label} token_type without String.Chars coercion" do
      value = unquote(Macro.escape(type))

      assert {:error, :invalid_token_type} ==
               Token.validate(Map.put(token(), "token_type", value), @scope, @did)
    end
  end

  for field <- ["access_token", "refresh_token"],
      {label, value} <- [
        {"nil", nil},
        {"empty", ""},
        {"number", 42},
        {"map", %{}},
        {"list", []},
        {"invalid UTF-8", <<255>>},
        {"oversized", String.duplicate("s", 16_385)},
        {"CR", "secret\r"},
        {"NUL", <<0>>}
      ] do
    test "rejects #{label} #{field} before encrypted persistence or header use" do
      value = unquote(Macro.escape(value))

      assert {:error, :invalid_token_fields} ==
               Token.validate(Map.put(token(), unquote(field), value), @scope, @did)
    end
  end

  for {label, value} <- [
        {"nil", nil},
        {"map", %{}},
        {"list", ["atproto"]},
        {"oversized", String.duplicate("s", 4_097)},
        {"newline", "atproto\n"}
      ] do
    test "rejects #{label} scope" do
      assert {:error, :insufficient_scope} ==
               Token.validate(
                 Map.put(token(), "scope", unquote(Macro.escape(value))),
                 @scope,
                 @did
               )
    end
  end

  for {label, value, reason} <- [
        {"nil", nil, :missing_subject},
        {"map", %{}, :invalid_subject},
        {"empty", "", :invalid_subject},
        {"oversized", String.duplicate("s", 2_049), :invalid_subject},
        {"NUL", <<0>>, :invalid_subject}
      ] do
    test "rejects #{label} bound subject" do
      assert {:error, unquote(reason)} ==
               Token.validate(Map.put(token(), "sub", unquote(Macro.escape(value))), @scope, @did)
    end
  end

  test "accepts extra scopes without allowing a missing requested permission" do
    assert :ok ==
             Token.validate(Map.put(token(), "scope", @scope <> " blob:image/*"), @scope, @did)

    assert {:error, :insufficient_scope} ==
             Token.validate(Map.put(token(), "scope", "atproto"), @scope, @did)
  end

  test "an empty requested permission set is not authorization" do
    assert {:error, :insufficient_scope} == Token.validate(token(), " ", @did)
  end

  test "refresh may omit subject but may not supply a malformed subject" do
    assert :ok == Token.validate(Map.delete(token(), "sub"), @scope)
    assert {:error, :invalid_subject} == Token.validate(Map.put(token(), "sub", %{}), @scope)
  end

  test "a different subject is not the identity bound to callback state" do
    assert {:error, :subject_mismatch} ==
             Token.validate(Map.put(token(), "sub", "did:plc:other"), @scope, @did)
  end

  test "non-object token responses reject without exceptions" do
    for value <- [nil, [], "token", 42] do
      assert {:error, :invalid_token_fields} == Token.validate(value, @scope, @did)
    end
  end

  defp token do
    %{
      "token_type" => "DPoP",
      "access_token" => "access",
      "refresh_token" => "refresh",
      "scope" => @scope,
      "sub" => @did
    }
  end
end

# end of test/pleroma/atproto/oauth_token_test.exs
