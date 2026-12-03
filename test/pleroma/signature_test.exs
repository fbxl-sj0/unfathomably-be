# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.SignatureTest do
  use Pleroma.DataCase

  import ExUnit.CaptureLog
  import Pleroma.Factory
  import Tesla.Mock
  import Mock

  alias Pleroma.Keys
  alias Pleroma.NativeSignatureFixture, as: SignatureFixture
  alias Pleroma.Signature
  alias Pleroma.StubbedHTTPSignaturesMock, as: HTTPSignaturesMock
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub

  @base58btc_alphabet "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"

  setup do
    clear_config([:instance, :federating], true)
    mock(fn env -> apply(HttpRequestMock, :request, [env]) end)
    :ok
  end

  @private_key "-----BEGIN RSA PRIVATE KEY-----\nMIIEpQIBAAKCAQEA48qb4v6kqigZutO9Ot0wkp27GIF2LiVaADgxQORZozZR63jH\nTaoOrS3Xhngbgc8SSOhfXET3omzeCLqaLNfXnZ8OXmuhJfJSU6mPUvmZ9QdT332j\nfN/g3iWGhYMf/M9ftCKh96nvFVO/tMruzS9xx7tkrfJjehdxh/3LlJMMImPtwcD7\nkFXwyt1qZTAU6Si4oQAJxRDQXHp1ttLl3Ob829VM7IKkrVmY8TD+JSlV0jtVJPj6\n1J19ytKTx/7UaucYvb9HIiBpkuiy5n/irDqKLVf5QEdZoNCdojOZlKJmTLqHhzKP\n3E9TxsUjhrf4/EqegNc/j982RvOxeu4i40zMQwIDAQABAoIBAQDH5DXjfh21i7b4\ncXJuw0cqget617CDUhemdakTDs9yH+rHPZd3mbGDWuT0hVVuFe4vuGpmJ8c+61X0\nRvugOlBlavxK8xvYlsqTzAmPgKUPljyNtEzQ+gz0I+3mH2jkin2rL3D+SksZZgKm\nfiYMPIQWB2WUF04gB46DDb2mRVuymGHyBOQjIx3WC0KW2mzfoFUFRlZEF+Nt8Ilw\nT+g/u0aZ1IWoszbsVFOEdghgZET0HEarum0B2Je/ozcPYtwmU10iBANGMKdLqaP/\nj954BPunrUf6gmlnLZKIKklJj0advx0NA+cL79+zeVB3zexRYSA5o9q0WPhiuTwR\n/aedWHnBAoGBAP0sDWBAM1Y4TRAf8ZI9PcztwLyHPzfEIqzbObJJnx1icUMt7BWi\n+/RMOnhrlPGE1kMhOqSxvXYN3u+eSmWTqai2sSH5Hdw2EqnrISSTnwNUPINX7fHH\njEkgmXQ6ixE48SuBZnb4w1EjdB/BA6/sjL+FNhggOc87tizLTkMXmMtTAoGBAOZV\n+wPuAMBDBXmbmxCuDIjoVmgSlgeRunB1SA8RCPAFAiUo3+/zEgzW2Oz8kgI+xVwM\n33XkLKrWG1Orhpp6Hm57MjIc5MG+zF4/YRDpE/KNG9qU1tiz0UD5hOpIU9pP4bR/\ngxgPxZzvbk4h5BfHWLpjlk8UUpgk6uxqfti48c1RAoGBALBOKDZ6HwYRCSGMjUcg\n3NPEUi84JD8qmFc2B7Tv7h2he2ykIz9iFAGpwCIyETQsJKX1Ewi0OlNnD3RhEEAy\nl7jFGQ+mkzPSeCbadmcpYlgIJmf1KN/x7fDTAepeBpCEzfZVE80QKbxsaybd3Dp8\nCfwpwWUFtBxr4c7J+gNhAGe/AoGAPn8ZyqkrPv9wXtyfqFjxQbx4pWhVmNwrkBPi\nZ2Qh3q4dNOPwTvTO8vjghvzIyR8rAZzkjOJKVFgftgYWUZfM5gE7T2mTkBYq8W+U\n8LetF+S9qAM2gDnaDx0kuUTCq7t87DKk6URuQ/SbI0wCzYjjRD99KxvChVGPBHKo\n1DjqMuECgYEAgJGNm7/lJCS2wk81whfy/ttKGsEIkyhPFYQmdGzSYC5aDc2gp1R3\nxtOkYEvdjfaLfDGEa4UX8CHHF+w3t9u8hBtcdhMH6GYb9iv6z0VBTt4A/11HUR49\n3Z7TQ18Iyh3jAUCzFV9IJlLIExq5Y7P4B3ojWFBN607sDCt8BMPbDYs=\n-----END RSA PRIVATE KEY-----"

  @public_key "-----BEGIN PUBLIC KEY-----\nMIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAw0P/Tq4gb4G/QVuMGbJo\nC/AfMNcv+m7NfrlOwkVzcU47jgESuYI4UtJayissCdBycHUnfVUd9qol+eznSODz\nCJhfJloqEIC+aSnuEPGA0POtWad6DU0E6/Ho5zQn5WAWUwbRQqowbrsm/GHo2+3v\neR5jGenwA6sYhINg/c3QQbksyV0uJ20Umyx88w8+TJuv53twOfmyDWuYNoQ3y5cc\nHKOZcLHxYOhvwg3PFaGfFHMFiNmF40dTXt9K96r7sbzc44iLD+VphbMPJEjkMuf8\nPGEFOBzy8pm3wJZw2v32RNW2VESwMYyqDzwHXGSq1a73cS7hEnc79gXlELsK04L9\nQQIDAQAB\n-----END PUBLIC KEY-----\n"

  defp make_fake_signature(key_id), do: "keyId=\"#{key_id}\""

  defp make_fake_conn(key_id),
    do: %Plug.Conn{req_headers: %{"signature" => make_fake_signature(key_id <> "#main-key")}}

  # The actor-key lookup receives the request-target headers added by the
  # verification entry point before it asks the signature library to verify.
  defp legacy_key_request(fixture) do
    fixture
    |> SignatureFixture.legacy_request(fixture.rsa)
    |> Plug.Conn.put_req_header("(request-target)", "get /signature-policy")
  end

  defp public_key_pem_from_private_key_pem(private_key_pem) do
    {:ok, _private_key, public_key} = Keys.keys_from_pem(private_key_pem)

    public_key_entry = :public_key.pem_entry_encode(:SubjectPublicKeyInfo, public_key)

    [public_key_entry]
    |> :public_key.pem_encode()
    |> IO.iodata_to_binary()
  end

  defp base58btc_encode(binary) do
    leading_zeroes = binary |> :binary.bin_to_list() |> Enum.take_while(&(&1 == 0)) |> length()
    encoded = binary |> :binary.decode_unsigned() |> encode_base58btc_integer("")
    String.duplicate("1", leading_zeroes) <> encoded
  end

  defp encode_base58btc_integer(0, encoded), do: encoded

  defp encode_base58btc_integer(integer, encoded) do
    character = binary_part(@base58btc_alphabet, rem(integer, 58), 1)
    encode_base58btc_integer(div(integer, 58), character <> encoded)
  end

  describe "key ID actor mapping" do
    test "maps a GoToSocial path-based main key to its actor" do
      assert Signature.key_id_to_actor_id("https://gts.example/users/alice/main-key") ==
               {:ok, "https://gts.example/users/alice"}
    end

    test "rejects malformed and credential-bearing key IDs before actor discovery" do
      assert Signature.key_id_to_actor_id(nil) == {:error, :invalid_key_id}
      assert Signature.key_id_to_actor_id("not a URL") == {:error, :invalid_key_id}

      assert Signature.key_id_to_actor_id("https://alice:secret@remote.example/main-key") ==
               {:error, :invalid_key_id}

      assert Signature.key_id_to_actor_id("acct:alice@remote.example/path") ==
               {:error, :invalid_key_id}
    end
  end

  describe "Ed25519 actor keys" do
    test "extracts actor-controlled JWK and Multikey representations once" do
      {public_key, _private_key} = :crypto.generate_key(:eddsa, :ed25519)
      actor_id = "https://remote.example/users/alice"
      multibase = "z" <> base58btc_encode(<<0xED, 0x01, public_key::binary>>)

      actor = %{
        "id" => actor_id,
        "verificationMethod" => [
          %{
            "id" => actor_id <> "#jwk",
            "controller" => actor_id,
            "publicKeyJwk" => %{
              "kty" => "OKP",
              "crv" => "Ed25519",
              "x" => Base.url_encode64(public_key, padding: false)
            }
          },
          %{
            "id" => actor_id <> "#multikey",
            "controller" => actor_id,
            "publicKeyMultibase" => multibase
          }
        ]
      }

      assert [pem] = Keys.ed25519_public_key_pems(actor)
      assert Keys.public_keys_from_pem(pem) == [{:ed25519, public_key}]
    end

    test "rejects Ed25519 methods controlled by another actor" do
      {public_key, _private_key} = :crypto.generate_key(:eddsa, :ed25519)

      actor = %{
        "id" => "https://remote.example/users/alice",
        "verificationMethod" => [
          %{
            "id" => "https://remote.example/users/mallory#key",
            "controller" => "https://remote.example/users/mallory",
            "publicKeyJwk" => %{
              "kty" => "OKP",
              "crv" => "Ed25519",
              "x" => Base.url_encode64(public_key, padding: false)
            }
          }
        ]
      }

      assert Keys.ed25519_public_key_pems(actor) == []
    end
  end

  describe "fetch_public_key/1" do
    test "it returns the key that verifies the request" do
      fixture = SignatureFixture.start()
      user = insert(:user, public_key: fixture.rsa.pem)
      conn = legacy_key_request(%{fixture | key_id: user.ap_id <> "#main-key"})

      assert Signature.fetch_public_key(conn) == {:ok, fixture.rsa.public}
    end

    test "accepts only an explicit HTTP default-port alias for a declared actor key" do
      fixture = SignatureFixture.start()
      actor_id = "http://#{fixture.host}/users/alice"
      explicit_default_port_actor_id = "http://#{fixture.host}:80/users/alice"

      fixture = %{
        fixture
        | actor_id: actor_id,
          key_id: explicit_default_port_actor_id <> "#main-key"
      }

      method = %{
        "id" => actor_id <> "#main-key",
        "owner" => actor_id,
        "publicKeyPem" => fixture.rsa.pem
      }

      user =
        insert(:user,
          local: false,
          keys: nil,
          ap_id: actor_id,
          nickname: "alice@#{fixture.host}",
          public_key: fixture.rsa.pem,
          actor_extensions: %{"publicKey" => method}
        )

      with_mock(User, get_or_fetch_by_ap_id: fn _actor_id -> {:ok, user} end) do
        assert Signature.fetch_public_key(legacy_key_request(fixture)) ==
                 {:ok, fixture.rsa.public}

        non_default_port_fixture = %{
          fixture
          | key_id: "http://#{fixture.host}:8080/users/alice#main-key"
        }

        assert Signature.fetch_public_key(
                 SignatureFixture.legacy_request(non_default_port_fixture, fixture.rsa)
               ) == {:error, :error}
      end
    end

    test "tries an exact explicit-port key ID before its canonical actor alias" do
      fixture = SignatureFixture.start()
      actor_id = "http://#{fixture.host}/users/alice"
      explicit_default_port_actor_id = "http://#{fixture.host}:80/users/alice"

      fixture = %{
        fixture
        | actor_id: actor_id,
          key_id: explicit_default_port_actor_id <> "#main-key"
      }

      method = %{
        "id" => explicit_default_port_actor_id <> "#main-key",
        "owner" => actor_id,
        "publicKeyPem" => fixture.rsa.pem
      }

      user =
        insert(:user,
          local: false,
          keys: nil,
          ap_id: actor_id,
          nickname: "alice@#{fixture.host}",
          public_key: fixture.rsa.pem,
          actor_extensions: %{"publicKey" => method}
        )

      with_mock(User, get_or_fetch_by_ap_id: fn _actor_id -> {:ok, user} end) do
        assert Signature.fetch_public_key(legacy_key_request(fixture)) ==
                 {:ok, fixture.rsa.public}
      end
    end

    test "it returns error when not found user" do
      capture_log(fn ->
        assert Signature.fetch_public_key(make_fake_conn("https://test-ap-id")) ==
                 {:error, :error}
      end)
    end

    test "it returns error if public key is nil" do
      user = insert(:user, public_key: nil)

      assert Signature.fetch_public_key(make_fake_conn(user.ap_id)) == {:error, :error}
    end

    test "it returns error if public key is malformed" do
      user = insert(:user, public_key: "not a pem")

      assert Signature.fetch_public_key(make_fake_conn(user.ap_id)) == {:error, :error}
    end

    test "validates a same-origin actor through a signed shared JSON-LD key document" do
      {public_key, private_key} = :crypto.generate_key(:eddsa, :ed25519)
      {:ok, request_counter} = Agent.start_link(fn -> 0 end)
      actor_id = "https://vervis.example/decks/issues"
      key_id = "https://vervis.example/akey1"
      date = Signature.signed_date()
      digest = "SHA-256=example"
      signed_headers = ["(request-target)", "host", "date", "digest", "activitypub-actor"]

      signing_headers = %{
        "(request-target)" => "post /users/alice/inbox",
        "activitypub-actor" => actor_id,
        "date" => date,
        "digest" => digest,
        "host" => "local.example"
      }

      encoded_signature =
        signing_headers
        |> HTTPSignatures.build_signing_string(signed_headers)
        |> then(&:crypto.sign(:eddsa, :none, &1, [private_key, :ed25519]))
        |> Base.encode64()

      signature =
        ~s(keyId="#{key_id}",) <>
          ~s(headers="#{Enum.join(signed_headers, " ")}",signature="#{encoded_signature}")

      conn = %Plug.Conn{
        method: "POST",
        request_path: "/users/alice/inbox",
        query_string: "",
        req_headers: [
          {"host", "local.example"},
          {"date", date},
          {"digest", digest},
          {"activitypub-actor", actor_id},
          {"signature", signature}
        ]
      }

      mock(fn
        %{method: :get, url: ^key_id} ->
          Agent.update(request_counter, &(&1 + 1))

          %Tesla.Env{
            method: :get,
            status: 200,
            url: key_id,
            headers: [{"content-type", "application/ld+json"}],
            body:
              Jason.encode!(%{
                "@context" => "https://w3id.org/security/v2",
                "@id" => key_id,
                "isShared" => true,
                "owner" => "https://vervis.example",
                "publicKeyPem" => Keys.ed25519_public_key_to_pem(public_key)
              })
          }

        %{method: :get, url: ^actor_id} ->
          Agent.update(request_counter, &(&1 + 1))

          %Tesla.Env{
            method: :get,
            status: 200,
            url: actor_id,
            headers: [{"content-type", "application/activity+json"}],
            body: Jason.encode!(%{"id" => actor_id, "publicKey" => key_id})
          }
      end)

      Mox.expect(HTTPSignaturesMock, :validate_conn, fn _conn ->
        raise ArgumentError, "legacy adapter cannot verify Ed25519"
      end)

      assert Signature.get_actor_id(conn) == {:ok, actor_id}
      assert Signature.fetch_public_key(conn) == {:ok, {:ed25519, public_key}}
      assert Signature.validate_signature(conn)
      assert Agent.get(request_counter, & &1) == 2
    end

    test "rejects a separate key document not listed by the claimed actor" do
      {public_key, _private_key} = :crypto.generate_key(:eddsa, :ed25519)
      actor_id = "https://forged-keys.example/users/victim"
      key_id = "https://forged-keys.example/akey1"

      conn = %Plug.Conn{
        req_headers: [
          {"activitypub-actor", actor_id},
          {"signature",
           ~s(keyId="#{key_id}",headers="host activitypub-actor",signature="invalid")}
        ]
      }

      mock(fn
        %{method: :get, url: ^key_id} ->
          %Tesla.Env{
            status: 200,
            url: key_id,
            headers: [{"content-type", "application/ld+json"}],
            body:
              Jason.encode!(%{
                "id" => key_id,
                "isShared" => true,
                "owner" => "https://forged-keys.example",
                "publicKeyPem" => Keys.ed25519_public_key_to_pem(public_key)
              })
          }

        %{method: :get, url: ^actor_id} ->
          %Tesla.Env{
            status: 200,
            url: actor_id,
            headers: [{"content-type", "application/activity+json"}],
            body: Jason.encode!(%{"id" => actor_id, "publicKey" => actor_id <> "#main-key"})
          }
      end)

      with_mock(User,
        get_or_fetch_by_ap_id: fn ^actor_id -> {:error, :not_found} end
      ) do
        assert Signature.fetch_public_key(conn) == {:error, :error}
      end
    end

    test "rejects an actor document served at a different actor ID" do
      {public_key, _private_key} = :crypto.generate_key(:eddsa, :ed25519)
      actor_id = "https://forged-actor.example/users/victim"
      key_id = "https://forged-actor.example/akey1"

      conn = %Plug.Conn{
        req_headers: [
          {"activitypub-actor", actor_id},
          {"signature",
           ~s(keyId="#{key_id}",headers="host activitypub-actor",signature="invalid")}
        ]
      }

      mock(fn
        %{method: :get, url: ^key_id} ->
          %Tesla.Env{
            status: 200,
            url: key_id,
            headers: [{"content-type", "application/ld+json"}],
            body:
              Jason.encode!(%{
                "id" => key_id,
                "isShared" => true,
                "owner" => "https://forged-actor.example",
                "publicKeyPem" => Keys.ed25519_public_key_to_pem(public_key)
              })
          }

        %{method: :get, url: ^actor_id} ->
          %Tesla.Env{
            status: 200,
            url: actor_id,
            headers: [{"content-type", "application/activity+json"}],
            body:
              Jason.encode!(%{
                "id" => "https://forged-actor.example/users/other",
                "publicKey" => key_id
              })
          }
      end)

      with_mock(User,
        get_or_fetch_by_ap_id: fn ^actor_id -> {:error, :not_found} end
      ) do
        assert Signature.fetch_public_key(conn) == {:error, :error}
      end
    end

    test "rejects a fetched actor row whose ID differs from the requested actor" do
      actor_id = "https://forged-actor.example/users/victim"

      foreign_user = %Pleroma.User{
        ap_id: "https://forged-actor.example/users/other",
        public_key: @public_key
      }

      with_mock(User,
        get_or_fetch_by_ap_id: fn ^actor_id -> {:ok, foreign_user} end
      ) do
        assert Signature.fetch_public_key(make_fake_conn(actor_id)) == {:error, :error}
      end
    end

    test "does not fetch a private redirect from a shared key document" do
      actor_id = "https://redirect-keys.example/decks/issues"
      key_id = "https://redirect-keys.example/akey1"

      conn = %Plug.Conn{
        req_headers: [
          {"activitypub-actor", actor_id},
          {"signature",
           ~s(keyId="#{key_id}",headers="host activitypub-actor",signature="invalid")}
        ]
      }

      mock(fn
        %{url: ^key_id} ->
          %Tesla.Env{
            status: 302,
            headers: [{"location", "http://127.0.0.1/private-key"}],
            body: ""
          }

        %{url: "http://127.0.0.1/private-key"} ->
          send(self(), :private_key_requested)
          %Tesla.Env{status: 200, body: "{}"}
      end)

      with_mock(User,
        get_or_fetch_by_ap_id: fn ^actor_id -> {:error, :not_found} end
      ) do
        assert Signature.fetch_public_key(conn) == {:error, :error}
      end

      refute_received :private_key_requested
    end

    test "does not map an unsigned or cross-origin actor header to a separate key" do
      key_id = "https://keys.example/akey1"

      unsigned_conn = %Plug.Conn{
        req_headers: [
          {"activitypub-actor", "https://keys.example/decks/issues"},
          {"signature", ~s(keyId="#{key_id}",headers="host",signature="invalid")}
        ]
      }

      cross_origin_conn = %Plug.Conn{
        req_headers: [
          {"activitypub-actor", "https://other.example/decks/issues"},
          {"signature",
           ~s(keyId="#{key_id}",headers="host activitypub-actor",signature="invalid")}
        ]
      }

      assert Signature.get_actor_id(unsigned_conn) == {:ok, key_id}
      assert Signature.get_actor_id(cross_origin_conn) == {:ok, key_id}
    end
  end

  describe "refetch_public_key/1" do
    test "it returns a refreshed key that verifies the request" do
      fixture = SignatureFixture.start()
      actor_id = fixture.actor_id

      actor =
        insert(:user,
          ap_id: actor_id,
          local: false,
          public_key: fixture.rsa.pem,
          last_refreshed_at: ~N[2000-01-01 00:00:00]
        )

      wire_request = SignatureFixture.legacy_request(fixture, fixture.rsa)
      assert Plug.Conn.get_req_header(wire_request, "(request-target)") == []

      with_mock ActivityPub, [:passthrough],
        make_user_from_ap_id: fn ^actor_id -> {:ok, actor} end do
        assert Signature.refetch_public_key(wire_request) ==
                 {:ok, fixture.rsa.public}

        assert_called(ActivityPub.make_user_from_ap_id(actor_id))
      end
    end

    test "refreshes a key for a legacy signature covering the query string" do
      fixture = SignatureFixture.start()
      path = "/signature-policy"
      query = "page=2"
      request = Plug.Test.conn("GET", path <> "?" <> query)
      headers = %{"host" => request.host, "date" => Signature.signed_date()}
      signed_headers = Map.put(headers, "(request-target)", "get " <> path <> "?" <> query)
      signed = HTTPSignatures.sign(fixture.rsa.private, fixture.key_id, signed_headers)
      request = %{request | req_headers: Map.to_list(Map.put(headers, "signature", signed))}

      insert(:user,
        ap_id: fixture.actor_id,
        local: false,
        public_key: fixture.rsa.pem,
        last_refreshed_at: NaiveDateTime.utc_now()
      )

      assert {:ok, key} = Signature.refetch_public_key(request)
      assert key == fixture.rsa.public
      assert {:error, :error} = Signature.refetch_public_key(%{request | query_string: "page=3"})
    end

    test "it returns error when not found user" do
      capture_log(fn ->
        {:error, _} = Signature.refetch_public_key(make_fake_conn("https://test-ap_id"))
      end)
    end

    test "reuses a recently refreshed actor key without another remote fetch" do
      fixture = SignatureFixture.start()
      actor_id = fixture.actor_id

      insert(:user,
        ap_id: actor_id,
        local: false,
        public_key: fixture.rsa.pem,
        last_refreshed_at: NaiveDateTime.utc_now()
      )

      with_mock(ActivityPub,
        make_user_from_ap_id: fn ^actor_id ->
          flunk("a fresh actor key must not trigger a remote actor fetch")
        end
      ) do
        assert Signature.refetch_public_key(legacy_key_request(fixture)) ==
                 {:ok, fixture.rsa.public}

        assert_not_called(ActivityPub.make_user_from_ap_id(actor_id))
      end
    end
  end

  describe "sign/2" do
    test "it returns signature headers" do
      user =
        insert(:user, %{
          ap_id: "https://mastodon.social/users/lambadalambda",
          keys: @private_key
        })

      assert Signature.sign(
               user,
               %{
                 host: "test.test",
                 "content-length": 100
               }
             ) ==
               "keyId=\"https://mastodon.social/users/lambadalambda#main-key\",algorithm=\"rsa-sha256\",headers=\"content-length host\",signature=\"sibUOoqsFfTDerquAkyprxzDjmJm6erYc42W5w1IyyxusWngSinq5ILTjaBxFvfarvc7ci1xAi+5gkBwtshRMWm7S+Uqix24Yg5EYafXRun9P25XVnYBEIH4XQ+wlnnzNIXQkU3PU9e6D8aajDZVp3hPJNeYt1gIPOA81bROI8/glzb1SAwQVGRbqUHHHKcwR8keiR/W2h7BwG3pVRy4JgnIZRSW7fQogKedDg02gzRXwUDFDk0pr2p3q6bUWHUXNV8cZIzlMK+v9NlyFbVYBTHctAR26GIAN6Hz0eV0mAQAePHDY1mXppbA8Gpp6hqaMuYfwifcXmcc+QFm4e+n3A==\""
    end

    test "it returns error" do
      user = insert(:user, %{ap_id: "https://mastodon.social/users/lambadalambda", keys: ""})

      assert Signature.sign(
               user,
               %{host: "test.test", "content-length": 100}
             ) == {:error, :invalid_signing_key}
    end
  end

  describe "validate_signature/1" do
    test "validates a legacy hs2019 signature with an Ed25519 actor key" do
      {public_key, private_key} = :crypto.generate_key(:eddsa, :ed25519)

      user =
        insert(:user,
          local: false,
          public_key: Keys.ed25519_public_key_to_pem(public_key),
          last_refreshed_at: NaiveDateTime.utc_now()
        )

      date = Signature.signed_date()
      signed_headers = ["(request-target)", "date", "host"]

      signing_string =
        HTTPSignatures.build_signing_string(
          %{
            "(request-target)" => "get /inbox",
            "date" => date,
            "host" => "example.com"
          },
          signed_headers
        )

      encoded_signature =
        :crypto.sign(:eddsa, :none, signing_string, [private_key, :ed25519])
        |> Base.encode64()

      signature =
        ~s(keyId="#{user.ap_id}#ed25519-key",algorithm="hs2019",) <>
          ~s(headers="#{Enum.join(signed_headers, " ")}",signature="#{encoded_signature}")

      conn = %Plug.Conn{
        method: "GET",
        request_path: "/inbox",
        query_string: "",
        req_headers: [
          {"host", "example.com"},
          {"date", date},
          {"signature", signature}
        ]
      }

      assert [{:ed25519, ^public_key}] = User.public_keys(user)

      assert {:ok, [{:ed25519, ^public_key}]} =
               User.get_or_fetch_public_keys_for_ap_id(user.ap_id)

      parsed_signature = HTTPSignatures.signature_for_conn(conn)
      assert parsed_signature["headers"] == signed_headers

      verification_headers =
        conn.req_headers
        |> Map.new()
        |> Map.put("(request-target)", "get /inbox")
        |> Map.put("(created)", parsed_signature["created"])
        |> Map.put("(expires)", parsed_signature["expires"])

      assert :crypto.verify(
               :eddsa,
               :none,
               HTTPSignatures.build_signing_string(verification_headers, signed_headers),
               Base.decode64!(parsed_signature["signature"]),
               [public_key, :ed25519]
             )

      Mox.expect(HTTPSignaturesMock, :validate_conn, fn _conn -> false end)

      assert Signature.validate_signature(conn)
    end

    test "validates a legacy signature with a non-first current actor key" do
      {wrong_public_key, _wrong_private_key} = :crypto.generate_key(:eddsa, :ed25519)
      {valid_public_key, valid_private_key} = :crypto.generate_key(:eddsa, :ed25519)

      public_keys =
        [wrong_public_key, valid_public_key]
        |> Enum.map_join("\n", &Keys.ed25519_public_key_to_pem/1)

      user =
        insert(:user,
          local: false,
          public_key: public_keys,
          last_refreshed_at: NaiveDateTime.utc_now()
        )

      date = Signature.signed_date()
      signed_headers = ["(request-target)", "date", "host"]

      signing_string =
        HTTPSignatures.build_signing_string(
          %{
            "(request-target)" => "get /inbox",
            "date" => date,
            "host" => "example.com"
          },
          signed_headers
        )

      encoded_signature =
        :crypto.sign(:eddsa, :none, signing_string, [valid_private_key, :ed25519])
        |> Base.encode64()

      signature =
        ~s(keyId="#{user.ap_id}#ed25519-key",algorithm="hs2019",) <>
          ~s(headers="#{Enum.join(signed_headers, " ")}",signature="#{encoded_signature}")

      conn = %Plug.Conn{
        method: "GET",
        request_path: "/inbox",
        query_string: "",
        req_headers: [
          {"host", "example.com"},
          {"date", date},
          {"signature", signature}
        ]
      }

      assert [{:ed25519, ^wrong_public_key}, {:ed25519, ^valid_public_key}] =
               User.public_keys(user)

      Mox.expect(HTTPSignaturesMock, :validate_conn, fn _conn -> false end)

      assert Signature.validate_signature(conn)
    end

    test "rejects duplicate legacy Signature parameters before validation" do
      conn = %Plug.Conn{
        method: "POST",
        request_path: "/inbox",
        query_string: "",
        req_headers: [
          {"signature",
           "keyId=\"https://example.com/first#main-key\",KEYID=\"https://example.com/second#main-key\""}
        ]
      }

      refute Signature.validate_signature(conn)
    end

    test "treats HTTP signature errors as failed validation" do
      user = insert(:user)
      date = Signature.signed_date()

      conn = %Plug.Conn{
        method: "GET",
        request_path: "/inbox",
        req_headers: [
          {"host", "example.com"},
          {"date", date},
          {"signature",
           "keyId=\"#{user.ap_id}#main-key\",headers=\"(request-target) date host\",signature=\"invalid\""}
        ]
      }

      Mox.expect(HTTPSignaturesMock, :validate_conn, fn _conn ->
        {:error, :request_target_header}
      end)

      assert Signature.validate_signature(conn) == false
    end

    test "rejects unbound legacy signatures before selecting an actor key" do
      user = insert(:user)
      date = Signature.signed_date()

      Mox.stub(HTTPSignaturesMock, :validate_conn, fn _conn ->
        send(self(), :key_verifier_called)
        false
      end)

      for headers <- ["date host", "(request-target) date"] do
        conn = %Plug.Conn{
          method: "GET",
          request_path: "/inbox",
          query_string: "",
          req_headers: [
            {"host", "example.com"},
            {"date", date},
            {"signature",
             "keyId=\"#{user.ap_id}#main-key\",headers=\"#{headers}\",signature=\"invalid\""}
          ]
        }

        assert {:error, :invalid_signature} = Signature.validate_signature_result(conn)
      end

      refute_received :key_verifier_called
    end

    test "rejects legacy signatures without a signed time" do
      conn = %Plug.Conn{
        method: "GET",
        request_path: "/inbox",
        query_string: "",
        req_headers: [
          {"host", "example.com"},
          {"signature",
           "keyId=\"https://example.com/users/alice#main-key\",headers=\"(request-target) host\",signature=\"invalid\""}
        ]
      }

      refute Signature.validate_signature(conn)
    end

    test "rejects stale legacy signatures before key validation" do
      conn = %Plug.Conn{
        method: "GET",
        request_path: "/inbox",
        query_string: "",
        req_headers: [
          {"host", "example.com"},
          {"date", "Fri, 23 Aug 2019 18:11:24 GMT"},
          {"signature",
           "keyId=\"https://example.com/users/alice#main-key\",headers=\"(request-target) date host\",signature=\"invalid\""}
        ]
      }

      refute Signature.validate_signature(conn)
    end

    test "rejects body-bearing legacy signatures without a signed digest" do
      conn = %Plug.Conn{
        method: "POST",
        request_path: "/inbox",
        query_string: "",
        req_headers: [
          {"host", "example.com"},
          {"date", Signature.signed_date()},
          {"signature",
           "keyId=\"https://example.com/users/alice#main-key\",headers=\"(request-target) date host\",signature=\"invalid\""}
        ]
      }

      refute Signature.validate_signature(conn)
    end

    test "falls back to historical public keys" do
      historical_public_key = public_key_pem_from_private_key_pem(@private_key)
      user = insert(:user, public_key: nil, public_key_history: [historical_public_key])
      date = Signature.signed_date()

      signature =
        Signature.sign(%User{ap_id: user.ap_id, keys: @private_key}, %{
          "host" => "example.com",
          "date" => date,
          "(request-target)" => "get /inbox"
        })

      conn = %Plug.Conn{
        method: "GET",
        request_path: "/inbox",
        query_string: "",
        req_headers: [
          {"host", "example.com"},
          {"date", date},
          {"signature", signature}
        ]
      }

      Mox.expect(HTTPSignaturesMock, :validate_conn, fn _conn -> false end)

      assert Signature.validate_signature(conn)
    end
  end

  describe "key_id_to_actor_id/1" do
    test "it properly deduces the actor id for misskey" do
      assert Signature.key_id_to_actor_id("https://example.com/users/1234/publickey") ==
               {:ok, "https://example.com/users/1234"}
    end

    test "it properly deduces the actor id for mastodon and pleroma" do
      assert Signature.key_id_to_actor_id("https://example.com/users/1234#main-key") ==
               {:ok, "https://example.com/users/1234"}
    end

    test "it deduces the actor id for gotoSocial" do
      assert Signature.key_id_to_actor_id("https://example.com/users/1234/main-key") ==
               {:ok, "https://example.com/users/1234"}
    end

    test "it calls webfinger for 'acct:' accounts" do
      with_mock(Pleroma.Web.WebFinger,
        finger: fn _ -> {:ok, %{"ap_id" => "https://gensokyo.2hu/users/raymoo"}} end
      ) do
        assert Signature.key_id_to_actor_id("acct:raymoo@gensokyo.2hu") ==
                 {:ok, "https://gensokyo.2hu/users/raymoo"}
      end
    end
  end

  describe "signed_date" do
    test "it returns formatted current date" do
      with_mock(NaiveDateTime, utc_now: fn -> ~N[2019-08-23 18:11:24.822233] end) do
        assert Signature.signed_date() == "Fri, 23 Aug 2019 18:11:24 GMT"
      end
    end

    test "it returns formatted date" do
      assert Signature.signed_date(~N[2019-08-23 08:11:24.822233]) ==
               "Fri, 23 Aug 2019 08:11:24 GMT"
    end
  end

  describe "future_valid_signature_delay/1" do
    test "defers a verified legacy signature until its signed date enters the normal window" do
      conn = future_signed_conn(10)

      Mox.expect(HTTPSignaturesMock, :validate_conn, fn _conn -> false end)

      refute Signature.validate_signature(conn)
      assert {:ok, seconds} = Signature.future_valid_signature_delay(conn)
      assert seconds in 295..305
    end

    test "does not defer a signature whose signed host was changed" do
      conn = future_signed_conn(10)
      headers = List.keyreplace(conn.req_headers, "host", 0, {"host", "other.example"})
      conn = %{conn | req_headers: headers}

      Mox.expect(HTTPSignaturesMock, :validate_conn, fn _conn -> false end)

      assert :error = Signature.future_valid_signature_delay(conn)
    end

    test "does not defer a signature more than twenty minutes in the future" do
      assert :error = 21 |> future_signed_conn() |> Signature.future_valid_signature_delay()
    end
  end

  defp future_signed_conn(minutes_ahead) do
    user = insert(:user, public_key: public_key_pem_from_private_key_pem(@private_key))

    date =
      NaiveDateTime.utc_now()
      |> NaiveDateTime.add(minutes_ahead * 60, :second)
      |> Signature.signed_date()

    digest = "SHA-256=example"

    signature =
      Signature.sign(%User{ap_id: user.ap_id, keys: @private_key}, %{
        "(request-target)" => "post /inbox",
        "date" => date,
        "digest" => digest,
        "host" => "example.com"
      })

    %Plug.Conn{
      method: "POST",
      request_path: "/inbox",
      query_string: "",
      req_headers: [
        {"host", "example.com"},
        {"date", date},
        {"digest", digest},
        {"signature", signature}
      ]
    }
  end
end

# end of signature_test.exs
