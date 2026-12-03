# Unfathomably: message_signatures_test.exs
# Exercises RFC 9421 request signing, replay limits, and malformed timestamps.
# Actor discovery and transport retries are tested in their own suites.
# Pleroma: A lightweight social networking server
# SPDX-FileCopyrightText: 2026 Unfathomably Authors
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.HTTP.MessageSignaturesTest do
  use ExUnit.Case, async: true

  alias Pleroma.HTTP.MessageSignatures
  alias Pleroma.Keys
  alias Pleroma.Web.Endpoint
  alias Plug.Conn

  @mldsa44_multicodec <<0x90, 0x24>>
  @mldsa44_public_key_bytes 1_312
  @mldsa44_signature_bytes 2_420

  defp signed_conn(body, opts \\ []) do
    {:ok, pem} = Keys.generate_rsa_pem()
    {:ok, private_key, public_key} = Keys.keys_from_pem(pem)
    digest = MessageSignatures.content_digest(body)
    path = Keyword.get(opts, :path, "/inbox")
    scheme = Endpoint.url() |> URI.parse() |> Map.fetch!(:scheme)
    target_uri = "#{scheme}://example.com#{path}"

    {:ok, signature_headers} =
      MessageSignatures.sign(
        private_key,
        "https://remote.example/users/alice#main-key",
        "POST",
        target_uri,
        %{"content-digest" => digest},
        Keyword.take(opts, [:created])
      )

    req_headers =
      [
        {"host", "example.com"},
        {"content-digest", digest}
      ] ++
        Enum.map(signature_headers, fn {name, value} ->
          {String.downcase(name), value}
        end)

    conn = %Conn{
      assigns: %{content_digest_valid: Keyword.get(opts, :digest_valid, true)},
      method: "POST",
      request_path: path,
      query_string: "",
      req_headers: req_headers
    }

    {conn, public_key}
  end

  defp signed_mldsa44_conn(body) do
    {public_key, private_key} = :crypto.generate_key(:mldsa44, [])
    actor_id = "https://remote.example/users/alice"
    key_id = actor_id <> "#mldsa44"
    multibase = "u" <> Base.url_encode64(@mldsa44_multicodec <> public_key, padding: false)
    digest = MessageSignatures.content_digest(body)
    created = System.system_time(:second)
    scheme = Endpoint.url() |> URI.parse() |> Map.fetch!(:scheme)
    target_uri = "#{scheme}://example.com/inbox"

    signature_parameters =
      ~s|("@method" "@target-uri" "content-digest");created=#{created};| <>
        ~s|keyid="#{key_id}";alg="ml-dsa-44"|

    signature_base =
      [
        "\"@method\": POST",
        "\"@target-uri\": #{target_uri}",
        "\"content-digest\": #{digest}",
        "\"@signature-params\": #{signature_parameters}"
      ]
      |> Enum.join("\n")

    signature = :crypto.sign(:mldsa44, :none, signature_base, private_key)

    conn = %Conn{
      assigns: %{content_digest_valid: true},
      method: "POST",
      request_path: "/inbox",
      query_string: "",
      req_headers: [
        {"host", "example.com"},
        {"content-digest", digest},
        {"signature-input", "sig1=#{signature_parameters}"},
        {"signature", "sig1=:#{Base.encode64(signature)}:"}
      ]
    }

    method = %{
      "id" => key_id,
      "type" => "Multikey",
      "controller" => actor_id,
      "publicKeyMultibase" => multibase
    }

    user = %{
      ap_id: actor_id,
      actor_extensions: %{"assertionMethod" => [method]}
    }

    {conn, user, key_id, public_key, method}
  end

  test "signs and validates an RFC 9421 ActivityPub request" do
    {conn, public_key} = signed_conn("{}")

    assert MessageSignatures.validate(conn, public_key)

    assert MessageSignatures.key_id(conn) ==
             {:ok, "https://remote.example/users/alice#main-key"}
  end

  test "rejects a signature when the parsed body digest did not match" do
    {conn, public_key} = signed_conn("{}", digest_valid: false)

    refute MessageSignatures.validate(conn, public_key)
  end

  test "rejects signatures outside the replay window" do
    created = System.system_time(:second) - 2 * 60 * 60
    {conn, public_key} = signed_conn("{}", created: created)

    refute MessageSignatures.validate(conn, public_key)
  end

  test "rejects duplicate signature labels" do
    {conn, public_key} = signed_conn("{}")
    [signature_input] = Conn.get_req_header(conn, "signature-input")

    conn =
      Conn.put_req_header(
        conn,
        "signature-input",
        signature_input <> "," <> signature_input
      )

    refute MessageSignatures.validate(conn, public_key)
  end

  test "rejects an expiry with missing creation time without raising" do
    {conn, public_key} = signed_conn("{}")
    [input] = Conn.get_req_header(conn, "signature-input")
    input = String.replace(input, ~r/;created=\d+/, "")
    input = input <> ";expires=#{System.system_time(:second) + 300}"
    conn = Conn.put_req_header(conn, "signature-input", input)

    refute MessageSignatures.validate(conn, public_key)
  end

  test "rejects non-integer creation times with an expiry without raising" do
    {conn, public_key} = signed_conn("{}")
    [input] = Conn.get_req_header(conn, "signature-input")

    for created <- ["\"invalid\"", "?1"] do
      malformed = String.replace(input, ~r/;created=\d+/, ";created=#{created}")
      malformed = malformed <> ";expires=#{System.system_time(:second) + 300}"
      request = Conn.put_req_header(conn, "signature-input", malformed)

      refute MessageSignatures.validate(request, public_key)
    end
  end

  test "rejects millisecond timestamps instead of treating them as seconds" do
    {conn, public_key} = signed_conn("{}", created: System.system_time(:millisecond))

    refute MessageSignatures.validate(conn, public_key)
  end

  test "verifies RFC 9421 ML-DSA-44 signatures from actor assertion keys" do
    if :mldsa44 in :crypto.supports(:public_keys) do
      {conn, user, key_id, public_key, _method} = signed_mldsa44_conn("{}")

      assert {:ok, [{:mldsa44, ^public_key}]} = Keys.signature_public_keys(user, key_id)
      assert MessageSignatures.validate(conn, {:mldsa44, public_key})

      history = Keys.public_key_history_entry(user)
      historical_user = Map.put(user, :public_key_history, [history])

      assert [{:mldsa44, ^public_key}] =
               Keys.historical_signature_public_keys(historical_user, key_id)
    end
  end

  test "does not use an ML-DSA key that is not delegated for assertions" do
    if :mldsa44 in :crypto.supports(:public_keys) do
      {_conn, user, key_id, _public_key, method} = signed_mldsa44_conn("{}")
      user = Map.put(user, :actor_extensions, %{"publicKey" => [method]})

      assert {:error, :invalid_signature} = Keys.signature_public_keys(user, key_id)
    end
  end

  test "binds ML-DSA-44 to its exact algorithm label and signature size" do
    if :mldsa44 in :crypto.supports(:public_keys) do
      {conn, _user, _key_id, public_key, _method} = signed_mldsa44_conn("{}")
      [signature_input] = Conn.get_req_header(conn, "signature-input")

      wrong_algorithm =
        Conn.put_req_header(
          conn,
          "signature-input",
          String.replace(signature_input, "ml-dsa-44", "ed25519")
        )

      refute MessageSignatures.validate(wrong_algorithm, {:mldsa44, public_key})

      short_signature = Base.encode64(:binary.copy(<<0>>, @mldsa44_signature_bytes - 1))
      wrong_size = Conn.put_req_header(conn, "signature", "sig1=:#{short_signature}:")

      refute MessageSignatures.validate(wrong_size, {:mldsa44, public_key})

      short_key = <<0::size(8 * (@mldsa44_public_key_bytes - 1))>>
      refute MessageSignatures.validate(conn, {:mldsa44, short_key})
    end
  end
end

# end of message_signatures_test.exs
