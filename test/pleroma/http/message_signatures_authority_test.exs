# Unfathomably BE - message_signatures_authority_test.exs
# Verifies RFC 9421 authority derivation and cryptographic request binding.
# Owns independent signature vectors, not actor discovery or peer transport.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.HTTP.MessageSignaturesAuthorityTest do
  use ExUnit.Case, async: true

  alias Pleroma.HTTP.MessageSignatures
  alias Plug.Conn

  setup_all do
    private_key = :public_key.generate_key({:rsa, 2048, 65_537})
    # Erlang's RSAPrivateKey record stores modulus/publicExponent at indices
    # two/three. Derive only the public tuple; never serialize the private key.
    public_key = {:RSAPublicKey, elem(private_key, 2), elem(private_key, 3)}
    {:ok, private_key: private_key, public_key: public_key}
  end

  defp signed_request(private_key, target, authority) do
    body = ~s({"type":"Accept"})
    digest = MessageSignatures.content_digest(body)
    created = System.system_time(:second)

    parameters =
      ~s|("@method" "@authority" "@target-uri" "content-digest");| <>
        ~s|keyid="https://peer.example/category/7#key";alg="rsa-v1_5-sha256";| <>
        ~s|tag="activitypub";nonce="test-nonce";created=#{created}|

    base =
      [
        ~s|"@method": POST|,
        ~s|"@authority": #{authority}|,
        ~s|"@target-uri": #{target}|,
        ~s|"content-digest": #{digest}|,
        ~s|"@signature-params": #{parameters}|
      ]
      |> Enum.join("\n")

    signature = :public_key.sign(base, :sha256, private_key)

    %{
      method: "POST",
      target_uri: target,
      body: body,
      headers: %{
        "content-digest" => digest,
        "signature-input" => "activitypub=#{parameters}",
        "signature" => "activitypub=:#{Base.encode64(signature)}:"
      }
    }
  end

  test "accepts authority coverage alongside the required full target", context do
    request =
      signed_request(context.private_key, "https://social.example/inbox", "social.example")

    assert :ok == MessageSignatures.validate_request_metadata(request)
    assert :ok == MessageSignatures.validate_result(request, context.public_key)
  end

  test "normalizes hostname case and the HTTPS default port", context do
    request =
      signed_request(context.private_key, "https://SOCIAL.EXAMPLE:443/inbox", "social.example")

    assert :ok == MessageSignatures.validate_result(request, context.public_key)
  end

  test "omits the HTTP default port", context do
    request =
      signed_request(context.private_key, "http://social.example:80/inbox", "social.example")

    assert :ok == MessageSignatures.validate_result(request, context.public_key)
  end

  test "retains a non-default port", context do
    request =
      signed_request(
        context.private_key,
        "https://social.example:8443/inbox",
        "social.example:8443"
      )

    assert :ok == MessageSignatures.validate_result(request, context.public_key)
  end

  test "retains brackets around an IPv6 authority", context do
    request =
      signed_request(
        context.private_key,
        "https://[2001:DB8::1]:8443/inbox",
        "[2001:db8::1]:8443"
      )

    assert :ok == MessageSignatures.validate_result(request, context.public_key)
  end

  test "a literal derived-component header cannot replace target authority", context do
    request = signed_request(context.private_key, "https://social.example/inbox", "other.example")
    request = put_in(request, [:headers, "@authority"], "other.example")

    assert {:error, :invalid_signature} ==
             MessageSignatures.validate_result(request, context.public_key)
  end

  test "authority support does not bypass body digest validation", context do
    request =
      signed_request(context.private_key, "https://social.example/inbox", "social.example")

    assert {:error, :invalid_content_digest} ==
             MessageSignatures.validate_result(%{request | body: "changed"}, context.public_key)
  end

  test "rejects user information in the authority", context do
    request =
      signed_request(context.private_key, "https://user@social.example/inbox", "social.example")

    assert {:error, :invalid_target_uri} == MessageSignatures.validate_request_metadata(request)
  end

  test "rejects duplicate Host fields before deriving authority", context do
    request =
      signed_request(context.private_key, "https://social.example/inbox", "social.example")

    conn = %Conn{
      method: "POST",
      request_path: "/inbox",
      query_string: "",
      assigns: %{content_digest_valid: true},
      req_headers:
        [{"host", "social.example"}, {"host", "other.example"}] ++ Map.to_list(request.headers)
    }

    assert {:error, :invalid_target_uri} == MessageSignatures.validate_request_metadata(conn)
  end
end

# end of message_signatures_authority_test.exs
